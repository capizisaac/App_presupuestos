/// Contrato para notificaciones locales del sistema operativo.
abstract interface class ServicioNotificaciones {
  Future<void> mostrar({
    required int id,
    required String titulo,
    required String mensaje,
  });

  /// Programa una notificación para [fecha] (hora local), aunque la app esté
  /// cerrada. Reemplaza otra programada con el mismo [id].
  Future<void> programar({
    required int id,
    required String titulo,
    required String mensaje,
    required DateTime fecha,
  });

  /// Retira una notificación (mostrada o programada) que dejó de ser cierta.
  Future<void> cancelar(int id);
}
