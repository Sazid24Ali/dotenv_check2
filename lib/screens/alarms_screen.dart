// lib/screens/alarms_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:dotenv_check/main.dart';
import 'dart:async';
import 'dart:convert';
import 'package:collection/collection.dart';

// Helper class to store parsed alarm data
class ParsedAlarm {
  final int id;
  final String title;
  final String? date;
  final String? time;
  final String alarmType; // e.g., 'Study Plan Alarm', 'Custom Alarm'
  final String? planTitle;

  ParsedAlarm({
    required this.id,
    required this.title,
    this.date,
    this.time,
    required this.alarmType,
    this.planTitle,
  });
}

class AlarmsScreen extends StatefulWidget {
  const AlarmsScreen({super.key});

  @override
  State<AlarmsScreen> createState() => _AlarmsScreenState();
}

class _AlarmsScreenState extends State<AlarmsScreen> {
  final TextEditingController _alarmTitleController = TextEditingController();
  List<ParsedAlarm> _parsedAlarms = [];
  bool _isLoading = true;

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
    setState(() {
      _isLoading = true;
    });

    final List<PendingNotificationRequest> pending =
        await flutterLocalNotificationsPlugin.pendingNotificationRequests();

    final List<ParsedAlarm> activeAlarms = [];
    final now = DateTime.now();

    for (var alarm in pending) {
      try {
        final payloadData = json.decode(alarm.payload ?? '{}');
        String alarmType = 'Custom Alarm';
        String? planTitle;
        String? scheduledDate;
        String? scheduledTime;

        if (payloadData.containsKey('planTitle')) {
          alarmType = 'Study Plan Alarm';
          planTitle = payloadData['planTitle'];
        }

        if (payloadData.containsKey('date')) {
          final scheduledDateTime = DateTime.parse(payloadData['date']);

          if (scheduledDateTime.isAfter(now)) {
            scheduledDate =
                '${scheduledDateTime.year}-${scheduledDateTime.month}-${scheduledDateTime.day}';
            scheduledTime = payloadData['time'];
            activeAlarms.add(
              ParsedAlarm(
                id: alarm.id,
                title: alarm.title ?? 'Unnamed Alarm',
                date: scheduledDate,
                time: scheduledTime,
                alarmType: alarmType,
                planTitle: planTitle,
              ),
            );
          } else {
            // Cancel expired alarms
            await flutterLocalNotificationsPlugin.cancel(alarm.id);
          }
        }
      } catch (e) {
        print('DEBUG: Failed to parse payload for alarm ${alarm.id}: $e');
      }
    }

    // Sort alarms by type and then by plan title for consistent grouping
    activeAlarms.sort((a, b) {
      int typeCompare = a.alarmType.compareTo(b.alarmType);
      if (typeCompare != 0) return typeCompare;
      if (a.planTitle != null && b.planTitle != null) {
        return a.planTitle!.compareTo(b.planTitle!);
      }
      return 0;
    });

    setState(() {
      _parsedAlarms = activeAlarms;
      _isLoading = false;
    });
  }

  Future<void> _showAlarmDialog({ParsedAlarm? alarmToEdit}) async {
    final TextEditingController titleController = TextEditingController();
    TimeOfDay selectedTime = TimeOfDay.now();
    DateTime selectedDate = DateTime.now();
    String dialogTitle = 'Set New Alarm';

    if (alarmToEdit != null) {
      dialogTitle = 'Edit Alarm';
      titleController.text = alarmToEdit.title;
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
        'alarmId': alarmId,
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
    // Group alarms by type (Custom or Study Plan)
    final Map<String, List<ParsedAlarm>> groupedAlarms = _parsedAlarms
        .groupListsBy((alarm) => alarm.alarmType);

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
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _parsedAlarms.isEmpty
            ? const Center(child: Text('No alarms scheduled.'))
            : ListView(
                children: [
                  if (groupedAlarms.containsKey('Study Plan Alarm'))
                    _buildAlarmGroup(
                      'Study Plan Alarms',
                      groupedAlarms['Study Plan Alarm']!,
                    ),
                  if (groupedAlarms.containsKey('Custom Alarm'))
                    _buildAlarmGroup(
                      'Custom Alarms',
                      groupedAlarms['Custom Alarm']!,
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

  Widget _buildAlarmGroup(String title, List<ParsedAlarm> alarms) {
    // Group study plan alarms by plan title
    final Map<String?, List<ParsedAlarm>> alarmsByPlan = alarms.groupListsBy(
      (alarm) => alarm.planTitle,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 16.0),
      elevation: 2,
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(title, style: Theme.of(context).textTheme.titleLarge),
        children: alarmsByPlan.keys.map((planTitle) {
          final planAlarms = alarmsByPlan[planTitle]!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (planTitle != null && title == 'Study Plan Alarms')
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: Text(
                    'Plan: $planTitle',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ...planAlarms.map((alarm) {
                return ListTile(
                  title: Text(alarm.title),
                  subtitle: Text(
                    'Scheduled for: ${alarm.date ?? 'N/A'} at ${alarm.time ?? 'N/A'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () {
                          _showAlarmDialog(alarmToEdit: alarm);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.cancel, color: Colors.red),
                        onPressed: () => _cancelAlarm(alarm.id),
                      ),
                    ],
                  ),
                );
              }).toList(),
              const Divider(),
            ],
          );
        }).toList(),
      ),
    );
  }
}
