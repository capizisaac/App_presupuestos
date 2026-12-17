/// Se lanza al intentar actualizar una entidad cuyo id ya no existe
/// (por ejemplo, porque fue eliminada desde otra pantalla).
class EntidadNoEncontradaException implements Exception {
  const EntidadNoEncontradaException(this.entidad, this.id);

  final String entidad;
  final int id;

  @override
  String toString() => 'EntidadNoEncontradaException: $entidad con id $id';
}
