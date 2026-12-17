import 'dart:async';

/// Sujeto del patrón Observador para la base de datos local.
///
/// Los repositorios llaman a [notificar] tras cada escritura indicando las
/// tablas afectadas; los streams creados con [observar] vuelven a ejecutar
/// su consulta y emiten el nuevo resultado automáticamente.
class NotificadorCambios {
  final StreamController<Set<String>> _cambios =
      StreamController<Set<String>>.broadcast();

  /// Stream crudo de conjuntos de tablas modificadas.
  Stream<Set<String>> get cambios => _cambios.stream;

  /// Informa que las [tablas] cambiaron.
  void notificar(Set<String> tablas) {
    if (tablas.isEmpty || _cambios.isClosed) return;
    _cambios.add(Set.unmodifiable(tablas));
  }

  /// Stream reactivo: emite el resultado de [consulta] al suscribirse y cada
  /// vez que se notifica un cambio en alguna de las [tablas].
  ///
  /// Si varias re-consultas se solapan, solo se emite la más reciente, de modo
  /// que los observadores nunca reciben un resultado obsoleto.
  Stream<T> observar<T>({
    required Set<String> tablas,
    required Future<T> Function() consulta,
  }) {
    late final StreamController<T> controller;
    StreamSubscription<Set<String>>? suscripcion;
    var ultimaSolicitud = 0;
    var cancelado = false;

    Future<void> emitir() async {
      final solicitud = ++ultimaSolicitud;
      try {
        final resultado = await consulta();
        if (!cancelado && solicitud == ultimaSolicitud) {
          controller.add(resultado);
        }
      } catch (error, stack) {
        if (!cancelado && solicitud == ultimaSolicitud) {
          controller.addError(error, stack);
        }
      }
    }

    controller = StreamController<T>(
      onListen: () {
        // Suscribirse ANTES de la primera consulta para no perder cambios
        // ocurridos mientras esta se ejecuta.
        suscripcion = cambios
            .where((afectadas) => afectadas.any(tablas.contains))
            .listen((_) => emitir());
        emitir();
      },
      onCancel: () async {
        cancelado = true;
        await suscripcion?.cancel();
        suscripcion = null;
      },
    );
    return controller.stream;
  }

  Future<void> cerrar() => _cambios.close();
}
