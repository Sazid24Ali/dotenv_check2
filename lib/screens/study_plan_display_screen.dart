// lib/screens/study_plan_display_screen.dart
import 'package:flutter/material.dart';
import '../models/study_plan_models.dart';
import '../models/syllabus_analyzer_models.dart';
import 'package:collection/collection.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:dotenv_check/main.dart';
import 'saved_plans_list_screen.dart'; // Import the saved plans screen

class StudyPlanDisplayScreen extends StatefulWidget {
  final StudyPlan plan;

  const StudyPlanDisplayScreen({super.key, required this.plan});

  @override
  State<StudyPlanDisplayScreen> createState() => _StudyPlanDisplayScreenState();
}

class _StudyPlanDisplayScreenState extends State<StudyPlanDisplayScreen> {
  late StudyPlan _currentPlan;
  late List<StudySession> _sessions;
  late List<Topic> _uncoveredTopics;
  late int _breakMinutes;
  late int _revisionMinutesPerDay;

  @override
  void initState() {
    super.initState();
    _currentPlan = widget.plan;
    _sessions = List.from(widget.plan.sessions);
    _uncoveredTopics = List.from(widget.plan.uncoveredTopics);

    _breakMinutes =
        _sessions.firstWhereOrNull((s) => s.isBreak)?.allocatedTimeMinutes ?? 5;
    _revisionMinutesPerDay =
        _sessions.firstWhereOrNull((s) => s.isRevision)?.allocatedTimeMinutes ??
        15;

    _recalculateAllSessionStartTimes();
    _recalculatePlanTotals();
  }

  String _formatTime(int minutes) {
    if (minutes < 0) return "N/A";
    final h = minutes ~/ 60;
    final m = minutes % 60;

    String hoursPart = '';
    String minutesPart = '';

    if (h > 0) {
      hoursPart = '${h}h';
    }
    if (m > 0) {
      minutesPart = '${m}m';
    }

    if (h == 0 && m == 0) return '0m';

    return [hoursPart, minutesPart].where((s) => s.isNotEmpty).join(' ');
  }

  void _recalculatePlanTotals() {
    _currentPlan = StudyPlan(
      planTitle: _currentPlan.planTitle,
      totalAllocatedTimeMinutesUserCommitment:
          _currentPlan.totalAllocatedTimeMinutesUserCommitment,
      deadline: _currentPlan.deadline,
      sessions: _sessions,
      totalRevisionTimeMinutes: _sessions
          .where((s) => s.isRevision)
          .fold(0, (sum, s) => sum + s.allocatedTimeMinutes),
      uncoveredTopics: _uncoveredTopics,
    );
    if (mounted) {
      setState(() {});
    }
  }

  void _recalculateAllSessionStartTimes() {
    _sessions.sort((a, b) {
      int dateCompare = a.scheduledDate!.compareTo(b.scheduledDate!);
      if (dateCompare != 0) return dateCompare;
      return _sessions.indexOf(a).compareTo(_sessions.indexOf(b));
    });

    final Map<DateTime, List<StudySession>> sessionsByDateTemp = {};
    for (var session in _sessions) {
      if (session.scheduledDate != null) {
        final normalizedDate = DateTime(
          session.scheduledDate!.year,
          session.scheduledDate!.month,
          session.scheduledDate!.day,
        );
        sessionsByDateTemp.putIfAbsent(normalizedDate, () => []).add(session);
      }
    }

    final sortedDates = sessionsByDateTemp.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    for (var day in sortedDates) {
      _recalculateSessionStartTimesForDay(day);
    }
  }

  void _recalculateSessionStartTimesForDay(DateTime day) {
    final List<StudySession> sessionsOnThisDay = _sessions
        .where(
          (s) =>
              s.scheduledDate != null &&
              DateTime(
                    s.scheduledDate!.year,
                    s.scheduledDate!.month,
                    s.scheduledDate!.day,
                  ) ==
                  DateTime(day.year, day.month, day.day),
        )
        .toList();

    sessionsOnThisDay.sort(
      (a, b) => _sessions.indexOf(a).compareTo(_sessions.indexOf(b)),
    );

    TimeOfDay planDailyStartTime = const TimeOfDay(hour: 9, minute: 0);
    final firstSessionOfDayInOriginalPlan = widget.plan.sessions
        .firstWhereOrNull(
          (s) =>
              s.scheduledDate != null &&
              DateTime(
                    s.scheduledDate!.year,
                    s.scheduledDate!.month,
                    s.scheduledDate!.day,
                  ) ==
                  DateTime(day.year, day.month, day.day),
        );
    if (firstSessionOfDayInOriginalPlan != null &&
        firstSessionOfDayInOriginalPlan.scheduledStartTime != null) {
      final parts = firstSessionOfDayInOriginalPlan.scheduledStartTime!.split(
        ':',
      );
      planDailyStartTime = TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      );
    }

    DateTime currentDailyRunningTime = DateTime(
      day.year,
      day.month,
      day.day,
      planDailyStartTime.hour,
      planDailyStartTime.minute,
    );

    for (int i = 0; i < sessionsOnThisDay.length; i++) {
      final session = sessionsOnThisDay[i];
      final globalIndex = _sessions.indexOf(session);

      if (globalIndex != -1) {
        _sessions[globalIndex] = _sessions[globalIndex].copyWith(
          scheduledStartTime: currentDailyRunningTime
              .toLocal()
              .toString()
              .substring(11, 16),
        );
        currentDailyRunningTime = currentDailyRunningTime.add(
          Duration(minutes: session.allocatedTimeMinutes),
        );
      }
    }
  }

  void _deleteSession(StudySession sessionToDelete) {
    setState(() {
      final int globalIndexToDelete = _sessions.indexOf(sessionToDelete);
      if (globalIndexToDelete != -1) {
        _sessions.removeAt(globalIndexToDelete);

        if (!sessionToDelete.isBreak &&
            globalIndexToDelete < _sessions.length) {
          final nextSession = _sessions[globalIndexToDelete];
          if (nextSession.isBreak && nextSession.unitName == 'User Break') {
            _sessions.removeAt(globalIndexToDelete);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Session and its break removed.')),
            );
          } else {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Session removed.')));
          }
        } else {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Session removed.')));
        }
      }
      _recalculateAllSessionStartTimes();
      _recalculatePlanTotals();
    });
  }

  void _rebuildBreaksAndRevision(DateTime day) {
    final List<StudySession> sessionsForDay = _sessions
        .where(
          (s) =>
              s.scheduledDate != null &&
              DateTime(
                    s.scheduledDate!.year,
                    s.scheduledDate!.month,
                    s.scheduledDate!.day,
                  ) ==
                  DateTime(day.year, day.month, day.day),
        )
        .toList();

    final List<StudySession> topicsForDay = sessionsForDay
        .where((s) => !s.isBreak && !s.isRevision)
        .toList();

    final List<StudySession> newSessionsForDay = [];
    for (int i = 0; i < topicsForDay.length; i++) {
      newSessionsForDay.add(topicsForDay[i]);
      if (i < topicsForDay.length - 1) {
        newSessionsForDay.add(
          StudySession(
            unitName: 'Break',
            topic: null,
            allocatedTimeMinutes: _breakMinutes,
            scheduledDate: day,
            isRevision: false,
            isBreak: true,
            scheduledStartTime: null,
          ),
        );
      }
    }

    final revisionSession = sessionsForDay.firstWhereOrNull(
      (s) => s.isRevision,
    );
    if (revisionSession != null) {
      newSessionsForDay.add(
        revisionSession.copyWith(scheduledDate: day, scheduledStartTime: null),
      );
    }

    _sessions.removeWhere(
      (s) =>
          s.scheduledDate != null &&
          DateTime(
                s.scheduledDate!.year,
                s.scheduledDate!.month,
                s.scheduledDate!.day,
              ) ==
              DateTime(day.year, day.month, day.day),
    );
    _sessions.addAll(newSessionsForDay);

    _sessions.sort((a, b) => a.scheduledDate!.compareTo(b.scheduledDate!));
  }

  void _moveSessionUp(int currentIndex, List<StudySession> sessionsForDay) {
    if (sessionsForDay[currentIndex].isBreak ||
        sessionsForDay[currentIndex].isRevision) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Breaks and Revision sessions cannot be moved.'),
        ),
      );
      return;
    }

    if (currentIndex <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Cannot move further up.')));
      return;
    }

    final sessionToMove = sessionsForDay[currentIndex];
    final previousSession = sessionsForDay[currentIndex - 1];

    if (previousSession.isRevision) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot move a topic before a revision session.'),
        ),
      );
      return;
    }

    final int globalIndexToMove = _sessions.indexOf(sessionToMove);
    final int globalIndexToSwapWith = _sessions.indexOf(previousSession);

    if (globalIndexToMove != -1 && globalIndexToSwapWith != -1) {
      setState(() {
        _sessions.removeAt(globalIndexToMove);
        _sessions.insert(globalIndexToSwapWith, sessionToMove);

        _rebuildBreaksAndRevision(sessionToMove.scheduledDate!);

        _recalculateAllSessionStartTimes();
        _recalculatePlanTotals();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Session moved up.')));
    }
  }

  void _moveSessionDown(int currentIndex, List<StudySession> sessionsForDay) {
    if (sessionsForDay[currentIndex].isBreak ||
        sessionsForDay[currentIndex].isRevision) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Breaks and Revision sessions cannot be moved.'),
        ),
      );
      return;
    }

    if (currentIndex >= sessionsForDay.length - 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot move further down.')),
      );
      return;
    }

    final sessionToMove = sessionsForDay[currentIndex];
    final nextSession = sessionsForDay[currentIndex + 1];

    if (nextSession.isRevision) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot move a topic after a revision session.'),
        ),
      );
      return;
    }

    final int globalIndexToMove = _sessions.indexOf(sessionToMove);
    final int globalIndexToSwapWith = _sessions.indexOf(nextSession);

    if (globalIndexToMove != -1 && globalIndexToSwapWith != -1) {
      setState(() {
        _sessions.removeAt(globalIndexToMove);
        _sessions.insert(globalIndexToSwapWith, sessionToMove);

        _rebuildBreaksAndRevision(sessionToMove.scheduledDate!);

        _recalculateAllSessionStartTimes();
        _recalculatePlanTotals();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Session moved down.')));
    }
  }

  void _addTopicRevision(StudySession parentTopicSession) async {
    final TextEditingController timeController = TextEditingController(
      text: '15',
    );
    final newTime = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Add Revision for ${parentTopicSession.topic?.topic} (minutes)',
        ),
        content: TextField(
          controller: timeController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Enter minutes'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(timeController.text) ?? 0),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (newTime != null && newTime > 0) {
      setState(() {
        final newRevisionSession = StudySession(
          unitName:
              'Revision for ${parentTopicSession.topic?.topic ?? 'Topic'}',
          topic: parentTopicSession.topic,
          allocatedTimeMinutes: newTime,
          scheduledDate: parentTopicSession.scheduledDate,
          isRevision: true,
          isBreak: false,
          scheduledStartTime: null,
        );

        final int parentIndex = _sessions.indexOf(parentTopicSession);

        final sessionsForDay = _sessions
            .where((s) => s.scheduledDate == parentTopicSession.scheduledDate)
            .toList();
        final lastSessionIndex = _sessions.indexOf(sessionsForDay.last);

        _sessions.insert(lastSessionIndex + 1, newRevisionSession);

        _recalculateAllSessionStartTimes();
        _recalculatePlanTotals();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added ${newTime} mins revision for ${parentTopicSession.topic?.topic ?? 'topic'}.',
          ),
        ),
      );
    }
  }

  void _addBreakAfterSession(StudySession parentSession) async {
    final TextEditingController timeController = TextEditingController(
      text: '5',
    );
    final newTime = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Add Break After ${parentSession.topic?.topic ?? parentSession.unitName} (minutes)',
        ),
        content: TextField(
          controller: timeController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Enter minutes'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(timeController.text) ?? 0),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (newTime != null && newTime > 0) {
      setState(() {
        final newBreakSession = StudySession(
          unitName: 'User Break',
          topic: null,
          allocatedTimeMinutes: newTime,
          scheduledDate: parentSession.scheduledDate,
          isRevision: false,
          isBreak: true,
          scheduledStartTime: null,
        );

        final int parentIndex = _sessions.indexOf(parentSession);

        _sessions.insert(parentIndex + 1, newBreakSession);

        _recalculateAllSessionStartTimes();
        _recalculatePlanTotals();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${newTime} mins break after session.')),
      );
    }
  }

  void _editSessionTime(StudySession sessionToEdit, String sessionType) async {
    final TextEditingController timeController = TextEditingController(
      text: sessionToEdit.allocatedTimeMinutes.toString(),
    );
    final newTime = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit ${sessionType} Time (minutes)'),
        content: TextField(
          controller: timeController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Enter new minutes'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(timeController.text) ?? 0),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newTime != null && newTime >= 0) {
      setState(() {
        final int sessionIndex = _sessions.indexOf(sessionToEdit);
        if (sessionIndex != -1) {
          _sessions[sessionIndex] = _sessions[sessionIndex].copyWith(
            allocatedTimeMinutes: newTime,
          );
          _recalculateAllSessionStartTimes();
          _recalculatePlanTotals();
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Updated ${sessionType} time to ${newTime} mins.'),
        ),
      );
    }
  }

  Future<void> _savePlan() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Saving plan...'),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      final String? savedPlansJsonString = prefs.getString('saved_study_plans');
      List<Map<String, dynamic>> savedPlansRaw = [];
      if (savedPlansJsonString != null && savedPlansJsonString.isNotEmpty) {
        savedPlansRaw = (json.decode(savedPlansJsonString) as List)
            .map((e) => e as Map<String, dynamic>)
            .toList();
      }

      final Map<String, dynamic> currentPlanJsonMap = _currentPlan.toJson();

      int existingIndex = savedPlansRaw.indexWhere(
        (element) => element['planTitle'] == _currentPlan.planTitle,
      );

      if (existingIndex != -1) {
        savedPlansRaw[existingIndex] = {
          'planTitle': _currentPlan.planTitle,
          'planData': currentPlanJsonMap,
          'timestamp': DateTime.now().toIso8601String(),
        };
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plan updated successfully!')),
        );
      } else {
        savedPlansRaw.insert(0, {
          'planTitle': _currentPlan.planTitle,
          'planData': currentPlanJsonMap,
          'timestamp': DateTime.now().toIso8601String(),
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plan saved successfully!')),
        );
      }

      if (savedPlansRaw.length > 20) {
        savedPlansRaw = savedPlansRaw.sublist(0, 20);
      }

      await prefs.setString('saved_study_plans', json.encode(savedPlansRaw));
      print('DEBUG: Study plan saved: ${_currentPlan.planTitle}');

      Navigator.pop(context);
    } catch (e, stacktrace) {
      print('Error saving plan: $e');
      print('Stacktrace: $stacktrace');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save plan: ${e.toString()}')),
      );
    }
  }

  Future<void> _setCustomAlarm() async {
    final TimeOfDay? pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (BuildContext context, Widget? child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        );
      },
    );

    if (pickedTime != null) {
      final now = DateTime.now();
      DateTime scheduledDate = DateTime(
        now.year,
        now.month,
        now.day,
        pickedTime.hour,
        pickedTime.minute,
      );

      if (scheduledDate.isBefore(now)) {
        scheduledDate = scheduledDate.add(const Duration(days: 1));
      }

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
      final NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
      );

      try {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          0,
          'Custom Study Alarm',
          'It\'s time for your daily reminder!',
          tz.TZDateTime.from(scheduledDate, tz.local),
          platformDetails,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          androidAllowWhileIdle: true,
          payload: 'custom_alarm',
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Alarm set for ${pickedTime.format(context)}!'),
          ),
        );
        print('DEBUG: Custom alarm set for ${scheduledDate.toLocal()}');
      } catch (e) {
        print('Error setting custom alarm: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to set alarm: ${e.toString()}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<DateTime, List<StudySession>> sessionsByDate = {};
    for (var session in _sessions) {
      if (session.scheduledDate != null) {
        final normalizedDate = DateTime(
          session.scheduledDate!.year,
          session.scheduledDate!.month,
          session.scheduledDate!.day,
        );
        sessionsByDate.putIfAbsent(normalizedDate, () => []).add(session);
      }
    }

    final sortedDates = sessionsByDate.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    int totalDaysInPlan = sortedDates.length;
    double averageMinutesPerDayInPlan = totalDaysInPlan > 0
        ? _sessions.fold(
                0,
                (sum, session) => sum + session.allocatedTimeMinutes,
              ) /
              totalDaysInPlan
        : 0;
    String averageHoursPerDayInPlan = (averageMinutesPerDayInPlan / 60)
        .toStringAsFixed(1);

    bool extendsBeyondDeadline = false;
    if (sortedDates.isNotEmpty) {
      final lastScheduledDate = sortedDates.last;
      if (lastScheduledDate.isAfter(_currentPlan.deadline)) {
        extendsBeyondDeadline = true;
      }
    }

    int totalScheduledTopicMinutes = _sessions
        .where((s) => !s.isRevision && !s.isBreak)
        .fold(0, (sum, session) => sum + session.allocatedTimeMinutes);

    int totalScheduledBreakMinutes = _sessions
        .where((s) => s.isBreak)
        .fold(0, (sum, session) => sum + session.allocatedTimeMinutes);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_currentPlan.planTitle),
            Text(
              'Target Deadline: ${_currentPlan.deadline.toLocal().year}-${_currentPlan.deadline.toLocal().month.toString().padLeft(2, '0')}-${_currentPlan.deadline.toLocal().day.toString().padLeft(2, '0')}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total Time Committed (by you until deadline): ${_formatTime(_currentPlan.totalAllocatedTimeMinutesUserCommitment)}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'Total Topics Scheduled: ${_formatTime(totalScheduledTopicMinutes)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Total Revision Scheduled: ${_formatTime(_currentPlan.totalRevisionTimeMinutes)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Total Breaks Scheduled: ${_formatTime(totalScheduledBreakMinutes)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Total Days in Plan: $totalDaysInPlan days',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Average Hours/Day (scheduled): $averageHoursPerDayInPlan hours',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (extendsBeyondDeadline)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Text(
                    'Note: This plan extends beyond your target deadline to cover all material. Consider adjusting daily time or deadline.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (_uncoveredTopics.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Uncovered Topics by Deadline (Please increase daily study or extend deadline):',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ..._uncoveredTopics.map(
                        (topic) => Text(
                          '• ${topic.topic} (${_formatTime(topic.estimatedTime)} remaining)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _savePlan,
                      icon: const Icon(Icons.save),
                      label: const Text('Save Plan'),
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sortedDates.length,
                itemBuilder: (context, index) {
                  final date = sortedDates[index];
                  final sessionsForDay = sessionsByDate[date]!;
                  final totalTimeForDay = sessionsForDay.fold<int>(
                    0,
                    (sum, session) => sum + session.allocatedTimeMinutes,
                  );

                  bool isPastDeadlineDay = date.isAfter(_currentPlan.deadline);

                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 8.0),
                    elevation: 3,
                    color: isPastDeadlineDay ? Colors.red.shade50 : null,
                    child: ExpansionTile(
                      title: Text(
                        '${date.toLocal().year}-${date.toLocal().month.toString().padLeft(2, '0')}-${date.toLocal().day.toString().padLeft(2, '0')}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: isPastDeadlineDay
                                  ? Colors.red.shade800
                                  : null,
                            ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total for day: ${_formatTime(totalTimeForDay)}',
                          ),
                          if (isPastDeadlineDay)
                            Text(
                              ' (Past Deadline)',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Colors.red.shade600,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                        ],
                      ),
                      children: sessionsForDay.map((session) {
                        return Card(
                          margin: const EdgeInsets.symmetric(
                            vertical: 4.0,
                            horizontal: 8.0,
                          ),
                          elevation: 1,
                          child: ExpansionTile(
                            key: PageStorageKey(session.hashCode),
                            leading: session.isBreak
                                ? const Icon(
                                    Icons.pause_circle_filled,
                                    color: Colors.green,
                                  )
                                : session.isRevision
                                ? const Icon(
                                    Icons.refresh,
                                    color: Colors.blueGrey,
                                  )
                                : const Icon(Icons.book),
                            title: Text(
                              session.isBreak
                                  ? 'Break Time!'
                                  : session.isRevision
                                  ? 'Revision Session'
                                  : session.topic?.topic ?? 'Unknown Topic',
                            ),
                            subtitle: Text(
                              '${session.scheduledStartTime != null ? '${session.scheduledStartTime} - ' : ''}'
                              '${session.unitName} - ${_formatTime(session.allocatedTimeMinutes)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!session.isBreak && !session.isRevision)
                                  IconButton(
                                    icon: const Icon(Icons.arrow_upward),
                                    onPressed:
                                        sessionsForDay.indexOf(session) > 0
                                        ? () => _moveSessionUp(
                                            sessionsForDay.indexOf(session),
                                            sessionsForDay,
                                          )
                                        : null,
                                  ),
                                if (!session.isBreak && !session.isRevision)
                                  IconButton(
                                    icon: const Icon(Icons.arrow_downward),
                                    onPressed:
                                        sessionsForDay.indexOf(session) <
                                            sessionsForDay.length - 1
                                        ? () => _moveSessionDown(
                                            sessionsForDay.indexOf(session),
                                            sessionsForDay,
                                          )
                                        : null,
                                  ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete,
                                    color: Colors.red,
                                  ),
                                  onPressed: () => _deleteSession(session),
                                ),
                              ],
                            ),
                            children: [
                              session.isBreak
                                  ? const Padding(
                                      padding: EdgeInsets.all(16.0),
                                      child: Text('Time to rest and recharge!'),
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (session.topic != null) ...[
                                            Text(
                                              'Importance: ${session.topic!.importance}, Difficulty: ${session.topic!.difficulty}',
                                            ),
                                            if (session
                                                .topic!
                                                .timeReasoning
                                                .isNotEmpty)
                                              Text(
                                                'Reasoning: ${session.topic!.timeReasoning}',
                                              ),
                                            if (session
                                                .topic!
                                                .resources
                                                .isNotEmpty)
                                              Text(
                                                'Resources: ${session.topic!.resources.join(', ')}',
                                              ),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceEvenly,
                                              children: [
                                                Expanded(
                                                  child: ElevatedButton.icon(
                                                    onPressed: () =>
                                                        _addTopicRevision(
                                                          session,
                                                        ),
                                                    icon: const Icon(
                                                      Icons.history,
                                                    ),
                                                    label: const Text(
                                                      'Add Topic Revision',
                                                    ),
                                                    style: ElevatedButton.styleFrom(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 4,
                                                            vertical: 8,
                                                          ),
                                                      textStyle:
                                                          const TextStyle(
                                                            fontSize: 12,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: ElevatedButton.icon(
                                                    onPressed: () =>
                                                        _addBreakAfterSession(
                                                          session,
                                                        ),
                                                    icon: const Icon(
                                                      Icons.free_breakfast,
                                                    ),
                                                    label: const Text(
                                                      'Add Break',
                                                    ),
                                                    style: ElevatedButton.styleFrom(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 4,
                                                            vertical: 8,
                                                          ),
                                                      textStyle:
                                                          const TextStyle(
                                                            fontSize: 12,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ] else if (session.isRevision) ...[
                                            const Text(
                                              'General review of covered material.',
                                            ),
                                            ElevatedButton.icon(
                                              onPressed: () => _editSessionTime(
                                                session,
                                                'Revision',
                                              ),
                                              icon: const Icon(Icons.edit),
                                              label: const Text(
                                                'Edit Revision Time',
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
