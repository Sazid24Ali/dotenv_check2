// lib/notification_service.dart
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
// import 'package:flutter_local_notifications_android/flutter_local_notifications_android.dart';
// import 'package:flutter_local_notifications_darwin/flutter_local_notifications_darwin.dart';

class NotificationService {
  static final _notifications = FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    tzdata.initializeTimeZones();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _notifications.initialize(initSettings);

    // Explicitly create a notification channel for alarms with a custom sound
    const AndroidNotificationChannel alarmChannel = AndroidNotificationChannel(
      'alarm_channel', // Same ID as used in alarms_screen.dart
      'Alarm Reminders',
      description: 'Daily alarms for custom reminders.',
      importance: Importance.max,
      sound: RawResourceAndroidNotificationSound('alarm_sound'),
      playSound: true,
    );

    // Also create the study plan channel explicitly
    const AndroidNotificationChannel studyChannel = AndroidNotificationChannel(
      'study_channel_id', // Same ID as used in study_plan_input_screen.dart
      'Study Reminders',
      description: 'Notifications for your scheduled study sessions',
      importance: Importance.high,
      playSound: true,
    );

    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(alarmChannel);

    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(studyChannel);
  }

  static Future<void> scheduleAlarm({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
  }) async {
    await _notifications.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledTime, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'alarm_channel', // Correct channel ID
          'Alarm Reminders',
          channelDescription: 'Daily alarms for custom reminders.',
          importance: Importance.max,
          priority: Priority.high,
          fullScreenIntent: true,
        ),
      ),
      androidAllowWhileIdle: true,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
