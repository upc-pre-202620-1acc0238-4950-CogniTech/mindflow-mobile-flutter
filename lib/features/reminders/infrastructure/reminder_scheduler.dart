import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
// Incluye los alias (por ejemplo "GMT") que Android puede informar como zona del teléfono.
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_settings.dart';
import '../domain/zone_resolver.dart';

abstract class ReminderScheduler {
  /// Pide el permiso de notificaciones. Devuelve false si el usuario lo niega.
  Future<bool> requestPermission();

  /// Reemplaza todo lo programado por [reminders].
  Future<void> replaceAll(List<DailyReminder> reminders);

  Future<void> cancelAll();
}

class LocalNotificationsReminderScheduler implements ReminderScheduler {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;

  Future<void> _ensureInitialized() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    tz_data.initializeTimeZones();
    String? deviceZone;
    try {
      deviceZone = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {
      deviceZone = null;
    }
    tz.setLocalLocation(tz.getLocation(resolveZoneName(
      deviceZone,
      DateTime.now().timeZoneOffset,
      tz.timeZoneDatabase.locations.containsKey,
    )));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  @override
  Future<bool> requestPermission() async {
    await _ensureInitialized();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
    return true;
  }

  @override
  Future<void> replaceAll(List<DailyReminder> reminders) async {
    await _ensureInitialized();
    await _plugin.cancelAll();
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: _nextInstanceOf(reminder.hour, reminder.minute),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'mindflow_reminders',
            'Recordatorios',
            channelDescription: 'Recordatorios de hábitos e hidratación',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        // Inexacto: no necesita el permiso de alarmas exactas y gasta menos batería.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _ensureInitialized();
    await _plugin.cancelAll();
  }

  tz.TZDateTime _nextInstanceOf(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!next.isAfter(now)) {
      next = tz.TZDateTime(tz.local, now.year, now.month, now.day + 1, hour, minute);
    }
    return next;
  }
}
