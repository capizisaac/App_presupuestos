import '../../domain/services/servicio_notificaciones.dart';

/// Notificaciones en la versión web: el navegador (Safari en iPhone) no puede
/// programar avisos locales con la app cerrada, así que no se envían. Las
/// alertas dentro de la app, los avisos de pago del Inicio y las barras en
/// rojo funcionan igual que en Android.
///
/// Tiene la misma forma que la versión móvil para que `main.dart` elija una u
/// otra con una importación condicional.
class NotificacionesLocales implements ServicioNotificaciones {
  Future<void> inicializar() async {}

  Future<void> solicitarPermiso() async {}

  @override
  Future<void> mostrar({
    required int id,
    required String titulo,
    required String mensaje,
  }) async {}

  @override
  Future<void> programar({
    required int id,
    required String titulo,
    required String mensaje,
    required DateTime fecha,
  }) async {}

  @override
  Future<void> cancelar(int id) async {}
}
