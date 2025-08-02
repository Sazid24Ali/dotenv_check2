// lib/screens/alarm_ring_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:dotenv_check/main.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class AlarmRingScreen extends StatefulWidget {
  final String alarmTitle;
  final int alarmId;

  const AlarmRingScreen({
    super.key,
    required this.alarmTitle,
    required this.alarmId,
  });

  @override
  State<AlarmRingScreen> createState() => _AlarmRingScreenState();
}

class _AlarmRingScreenState extends State<AlarmRingScreen> {
  @override
  void initState() {
    super.initState();
    // Enable the screen to stay on while the alarm is ringing
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    // Disable the screen staying on when the alarm is dismissed
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _cancelAlarm() async {
    await flutterLocalNotificationsPlugin.cancel(widget.alarmId);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red.shade900,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.alarm_on, size: 120, color: Colors.white),
              const SizedBox(height: 24),
              Text(
                'ALARM!',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.alarmTitle,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 48),
              ElevatedButton.icon(
                onPressed: _cancelAlarm,
                icon: const Icon(Icons.alarm_off),
                label: const Text('CANCEL ALARM'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.red.shade900,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
