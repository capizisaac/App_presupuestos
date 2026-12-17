import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/services/servicio_notificaciones.dart';
import '../../registro.dart';

/// Notificaciones locales (sin servidor) con `flutter_local_notifications`.
///
/// Un fallo de la plataforma nunca interrumpe el registro de movimientos: las
/// alertas internas y la barra en rojo siguen funcionando.
class NotificacionesLocales implements ServicioNotificaciones {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _listo = false;

  Future<void> inicializar() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          // Silueta blanca: Android exige íconos monocromos en la barra.
          android: AndroidInitializationSettings('ic_notificacion'),
          iOS: DarwinInitializationSettings(),
          macOS: DarwinInitializationSettings(),
          linux: LinuxInitializationSettings(defaultActionName: 'Abrir'),
          windows: WindowsInitializationSettings(
            appName: 'Finanzas',
            appUserModelId: 'io.github.capizisaac.finanzas',
            guid: '7c1f3b52-6a0e-4d3b-9b8a-2f4d5e6a7b8c',
          ),
        ),
      );
      _listo = true;
    } catch (e) {
      registrarError('Notificaciones no disponibles', e);
    }
  }

  /// Android 13+ exige pedir el permiso en ejecución (iOS lo pide al iniciar).
  Future<void> solicitarPermiso() async {
    if (!_listo) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (e) {
      registrarError('No se pudo pedir el permiso de notificaciones', e);
    }
  }

  @override
  Future<void> cancelar(int id) async {
    if (!_listo) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      registrarError('No se pudo retirar la notificación', e);
    }
  }

  /// Recordatorios de pago de tarjeta. Se programan como alarma inexacta:
  /// no requieren permisos extra y Android puede retrasarlos unos minutos.
  /// Tras reiniciar el teléfono se reprograman al abrir la app.
  @override
  Future<void> programar({
    required int id,
    required String titulo,
    required String mensaje,
    required DateTime fecha,
  }) async {
    if (!_listo) return;
    try {
      // Un instante absoluto en UTC evita depender de la base de zonas
      // horarias: Android lo muestra en la hora local del teléfono.
      await _plugin.zonedSchedule(
        id: id,
        title: titulo,
        body: mensaje,
        scheduledDate: tz.TZDateTime.from(fecha.toUtc(), tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'recordatorios_pago',
            'Recordatorios de pago',
            channelDescription: 'Aviso 3 días antes del pago de una tarjeta',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      registrarError('No se pudo programar el recordatorio', e);
    }
  }

  @override
  Future<void> mostrar({
    required int id,
    required String titulo,
    required String mensaje,
  }) async {
    if (!_listo) return;
    try {
      await _plugin.show(
        id: id,
        title: titulo,
        body: mensaje,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'alertas_presupuesto',
            'Alertas de presupuesto',
            channelDescription: 'Avisos al superar el límite de gasto',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      registrarError('No se pudo mostrar la notificación', e);
    }
  }
}
