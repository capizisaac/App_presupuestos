/// Error de validación de reglas de negocio del dominio.
///
/// Se lanza cuando una entidad se construye con datos inválidos
/// (montos negativos, porcentajes fuera de rango, nombres vacíos, etc.).
/// Es una [Exception] (no un [Error]) porque normalmente se origina en datos
/// ingresados por el usuario y la capa de presentación debe poder capturarla.
class ValidacionException implements Exception {
  const ValidacionException(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'ValidacionException: $mensaje';
}
