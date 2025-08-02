// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:dotenv_check/screens/main_screen.dart';
import 'package:dotenv_check/notification_service.dart';
import 'package:dotenv_check/screens/alarm_ring_screen.dart';
import 'dart:convert';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) {
  if (notificationResponse.payload != null) {
    final payloadData = json.decode(notificationResponse.payload!);
    if (payloadData['alarmId'] != null && payloadData['title'] != null) {
      runApp(
        MaterialApp(
          home: AlarmRingScreen(
            alarmTitle: payloadData['title'],
            alarmId: payloadData['alarmId'],
          ),
        ),
      );
    }
    debugPrint(
      'notificationTapBackground payload: ${notificationResponse.payload}',
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: ".env");
    print("Environment variables loaded successfully.");
  } catch (e) {
    print("Error loading .env file: $e");
  }

  await _initPermissions();
  await NotificationService.initialize();

  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

  runApp(const MyApp());
}

Future<void> _initPermissions() async {
  await Permission.notification.request();
  await Permission.scheduleExactAlarm.request();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Syllabus AI Analyzer',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
        ),
      ),
      home: const MainScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
