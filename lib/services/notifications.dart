import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Daily local reminder to review memory slides.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _dailyId = 1;

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    _useDeviceTimezone();
    const init = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(init);
  }

  /// Picks a timezone whose current UTC offset (and abbreviation, if possible)
  /// matches the device. Avoids a native timezone plugin. The reminder is
  /// re-scheduled on every app launch, so a DST change is corrected next launch.
  static void _useDeviceTimezone() {
    final now = DateTime.now();
    final offsetMs = now.timeZoneOffset.inMilliseconds;
    tz.Location? best;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      final z = loc.timeZone(now.millisecondsSinceEpoch);
      if (z.offset != offsetMs) continue;
      best ??= loc;
      if (z.abbreviation == now.timeZoneName) {
        best = loc;
        break;
      }
    }
    tz.setLocalLocation(best ?? tz.getLocation('UTC'));
  }

  static Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final a = await android?.requestNotificationsPermission();
    final i = await ios?.requestPermissions(alert: true, badge: true, sound: true);
    return (a ?? true) && (i ?? true);
  }

  static Future<void> scheduleDaily(int hour, int minute) async {
    await _plugin.cancel(_dailyId);
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (when.isBefore(now)) when = when.add(const Duration(days: 1));

    await _plugin.zonedSchedule(
      _dailyId,
      'حان وقت مراجعة شرائحك',
      'اختبار قصير يثبّت ما درسته.',
      when,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'review_reminders',
          'تذكيرات المراجعة',
          channelDescription: 'تذكير يومي لمراجعة شرائح الذاكرة',
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> cancelAll() => _plugin.cancelAll();
}
