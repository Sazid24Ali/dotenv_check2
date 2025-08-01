// lib/screens/alarms_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:dotenv_check/main.dart';
import 'dart:async';
import 'dart:convert';

class AlarmsScreen extends StatefulWidget {
  const AlarmsScreen({super.key});

  @override
  State<AlarmsScreen> createState() => _AlarmsScreenState();
}

class _AlarmsScreenState extends State<AlarmsScreen> {
  final TextEditingController _alarmTitleController = TextEditingController();
  List<PendingNotificationRequest> _pendingNotifications = [];

  @override
  void initState() {
    super.initState();
    _loadPendingNotifications();
  }

  @override
  void dispose() {
    _alarmTitleController.dispose();
    super.dispose();
  }

  Future<void> _loadPendingNotifications() async {
    final List<PendingNotificationRequest> pending =
        await flutterLocalNotificationsPlugin.pendingNotificationRequests();
    setState(() {
      _pendingNotifications = pending;
    });
  }

  Future<void> _showAlarmDialog({
    PendingNotificationRequest? alarmToEdit,
  }) async {
    final TextEditingController titleController = TextEditingController();
    TimeOfDay selectedTime = TimeOfDay.now();
    DateTime selectedDate = DateTime.now();
    String dialogTitle = 'Set New Alarm';

    if (alarmToEdit != null) {
      dialogTitle = 'Edit Alarm';
      titleController.text = alarmToEdit.title ?? '';
      // We can't pre-fill date/time reliably from pending requests, so just default to now.
    }

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateInDialog) {
            return AlertDialog(
              title: Text(dialogTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Alarm Name',
                        hintText: 'e.g., "Morning Study"',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      title: const Text('Alarm Time'),
                      subtitle: Text(selectedTime.format(context)),
                      trailing: const Icon(Icons.access_time),
                      onTap: () async {
                        final TimeOfDay? newTime = await showTimePicker(
                          context: context,
                          initialTime: selectedTime,
                        );
                        if (newTime != null) {
                          setStateInDialog(() {
                            selectedTime = newTime;
                          });
                        }
                      },
                    ),
                    ListTile(
                      title: const Text('Alarm Date'),
                      subtitle: Text(
                        '${selectedDate.year}-${selectedDate.month}-${selectedDate.day}',
                      ),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final DateTime? newDate = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365 * 5),
                          ),
                        );
                        if (newDate != null) {
                          setStateInDialog(() {
                            selectedDate = newDate;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    _scheduleCustomAlarm(
                      alarmId:
                          alarmToEdit?.id ??
                          DateTime.now().millisecondsSinceEpoch.remainder(
                            2147483647,
                          ),
                      title: titleController.text,
                      date: selectedDate,
                      time: selectedTime,
                    );
                    Navigator.pop(context);
                  },
                  child: Text(
                    alarmToEdit != null ? 'Save Changes' : 'Set Alarm',
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _scheduleCustomAlarm({
    required int alarmId,
    required String title,
    required DateTime date,
    required TimeOfDay time,
  }) async {
    String alarmTitle = title.isNotEmpty ? title : 'Custom Alarm';

    final now = DateTime.now();
    DateTime scheduledDate = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    if (scheduledDate.isBefore(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot set alarm in the past.')),
      );
      return;
    }

    try {
      final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
          flutterLocalNotificationsPlugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      if (androidImplementation != null) {
        final bool? hasPermission = await androidImplementation
            .requestExactAlarmsPermission();
        if (hasPermission != true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Exact alarm permission denied. Cannot schedule an exact alarm.',
              ),
            ),
          );
          return;
        }
      }

      await flutterLocalNotificationsPlugin.cancel(alarmId);

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'alarm_channel',
            'Alarm Reminders',
            channelDescription: 'Daily alarms for custom reminders.',
            importance: Importance.max,
            priority: Priority.high,
            ticker: 'Custom Alarm',
            sound: RawResourceAndroidNotificationSound('alarm_sound'),
          );
      const DarwinNotificationDetails iOSDetails = DarwinNotificationDetails();
      final NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: iOSDetails,
      );

      final String payload = json.encode({
        'title': alarmTitle,
        'date': scheduledDate.toIso8601String(),
        'time': time.format(context),
      });

      await flutterLocalNotificationsPlugin.zonedSchedule(
        alarmId,
        alarmTitle,
        'It\'s time for your daily reminder!',
        tz.TZDateTime.from(scheduledDate, tz.local),
        platformDetails,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        androidAllowWhileIdle: true,
        payload: payload,
      );

      _loadPendingNotifications();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Alarm set for ${time.format(context)} on ${date.month}/${date.day}.',
          ),
        ),
      );
    } catch (e, stacktrace) {
      print('ERROR: Failed to schedule alarm: $e');
      print('Stacktrace: $stacktrace');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to set alarm. Check console for details.'),
        ),
      );
    }
  }

  Future<void> _cancelAlarm(int id) async {
    await flutterLocalNotificationsPlugin.cancel(id);
    _loadPendingNotifications();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Alarm canceled.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Alarms'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPendingNotifications,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Expanded(
              child: _pendingNotifications.isEmpty
                  ? const Center(child: Text('No alarms scheduled.'))
                  : ListView.builder(
                      itemCount: _pendingNotifications.length,
                      itemBuilder: (context, index) {
                        final alarm = _pendingNotifications[index];
                        String? scheduledDate;
                        String? scheduledTime;

                        try {
                          final payloadData = json.decode(
                            alarm.payload ?? '{}',
                          );
                          if (payloadData.containsKey('date')) {
                            final parsedDate = DateTime.parse(
                              payloadData['date'],
                            );
                            scheduledDate =
                                '${parsedDate.year}-${parsedDate.month}-${parsedDate.day}';
                          }
                          if (payloadData.containsKey('time')) {
                            scheduledTime = payloadData['time'];
                          }
                        } catch (e) {
                          // Silently ignore if payload is not a valid JSON
                        }

                        return ListTile(
                          title: Text(alarm.title ?? 'Unnamed Alarm'),
                          // FIX: Subtitle to display the scheduled time and date from the payload
                          subtitle: Text(
                            'Scheduled for: ${scheduledDate ?? 'N/A'} at ${scheduledTime ?? 'N/A'}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.edit,
                                  color: Colors.blue,
                                ),
                                onPressed: () {
                                  _showAlarmDialog(alarmToEdit: alarm);
                                },
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.cancel,
                                  color: Colors.red,
                                ),
                                onPressed: () => _cancelAlarm(alarm.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAlarmDialog(),
        tooltip: 'Add new alarm',
        child: const Icon(Icons.alarm_add),
      ),
    );
  }
}
