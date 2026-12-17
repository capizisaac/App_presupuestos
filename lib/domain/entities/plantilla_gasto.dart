import '../exceptions/validacion_exception.dart';
import 'transaccion.dart';

/// Plantilla de gasto recurrente para servicios variables (agua, luz, internet…).
///
/// **No tiene monto fijo** y **no se descuenta automáticamente**: guarda solo
/// nombre y categoría predefinidos. Cada mes el usuario elige la plantilla,
/// digita el monto real y confirma ([generarGasto]).
class PlantillaGasto {
  PlantillaGasto({
    this.id,
    required String nombre,
    this.categoriaId,
    String nota = '',
    this.diaRecordatorio,
  }) : nombre = nombre.trim(),
       nota = nota.trim() {
    if (this.nombre.isEmpty) {
      throw const ValidacionException(
        'El nombre de la plantilla no puede estar vacío.',
      );
    }
    final dia = diaRecordatorio;
    if (dia != null && (dia < 1 || dia > 31)) {
      throw ValidacionException(
        'El día de recordatorio debe estar entre 1 y 31 (recibido: $dia).',
      );
    }
  }

  final int? id;
  final String nombre;

  /// Categoría predefinida; `null` si la categoría original fue eliminada.
  final int? categoriaId;
  final String nota;

  /// Día del mes sugerido para recordar el pago (opcional, solo informativo).
  final int? diaRecordatorio;

  /// Crea el gasto del mes con el [monto] digitado por el usuario.
  ///
  /// La transacción resultante aún no está persistida: debe guardarse
  /// explícitamente (confirmación del usuario).
  Transaccion generarGasto({
    required double monto,
    DateTime? fecha,
    String? descripcion,
  }) => Transaccion.gasto(
    monto: monto,
    fecha: fecha ?? DateTime.now(),
    categoriaId: categoriaId,
    descripcion: descripcion ?? nombre,
    plantillaId: id,
  );

  PlantillaGasto copyWith({
    int? id,
    String? nombre,
    int? categoriaId,
    bool limpiarCategoria = false,
    String? nota,
    int? diaRecordatorio,
    bool limpiarDiaRecordatorio = false,
  }) => PlantillaGasto(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    categoriaId: limpiarCategoria ? null : categoriaId ?? this.categoriaId,
    nota: nota ?? this.nota,
    diaRecordatorio: limpiarDiaRecordatorio
        ? null
        : diaRecordatorio ?? this.diaRecordatorio,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlantillaGasto &&
          other.id == id &&
          other.nombre == nombre &&
          other.categoriaId == categoriaId &&
          other.nota == nota &&
          other.diaRecordatorio == diaRecordatorio;

  @override
  int get hashCode =>
      Object.hash(id, nombre, categoriaId, nota, diaRecordatorio);

  @override
  String toString() =>
      'PlantillaGasto(id: $id, nombre: $nombre, categoriaId: $categoriaId)';
}
