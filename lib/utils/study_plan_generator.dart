// lib/utils/study_plan_generator.dart

import 'dart:math';

import '../models/syllabus_analyzer_models.dart';
import '../models/study_plan_models.dart';
import 'package:flutter/material.dart'; // For TimeOfDay

class StudyPlanGenerator {
  /// Generates a study plan with topic sessions, breaks, and a revision session at the end of each day.
  ///
  /// Parameters:
  /// - [planTitle]: Name of the study plan.
  /// - [totalAllocatedTimeMinutesUserCommitment]: Total minutes user commits until deadline.
  /// - [deadline]: Final study deadline date.
  /// - [minutesPerDayForTopics]: Number of minutes per day allocated for topics only (excluding breaks/revision).
  /// - [revisionMinutesPerDay]: Minutes per day reserved for revision session at day end.
  /// - [dailyStudyStartTime]: Time of day to start study sessions.
  /// - [breakMinutes]: Minutes to insert as break after each topic session.
  /// - [syllabus]: Parsed syllabus data containing units and topics.
  static StudyPlan generatePlan({
    required String planTitle,
    required int totalAllocatedTimeMinutesUserCommitment,
    required DateTime deadline,
    required int minutesPerDayForTopics,
    required int revisionMinutesPerDay,
    required TimeOfDay dailyStudyStartTime,
    required int breakMinutes,
    required SyllabusAnalysisResponse syllabus,
  }) {
    print('DEBUG: --- Study Plan Generation Started ---');
    print('DEBUG: Plan Title: $planTitle');
    print('DEBUG: Minutes Per Day for Topics: $minutesPerDayForTopics');
    print('DEBUG: Minutes Per Day for Revision: $revisionMinutesPerDay');
    print('DEBUG: Break Minutes After Each Session: $breakMinutes');
    print('DEBUG: Deadline: $deadline');
    print(
      'DEBUG: Daily Study Start Time: ${dailyStudyStartTime.hour.toString().padLeft(2, '0')}:${dailyStudyStartTime.minute.toString().padLeft(2, '0')}',
    );
    print(
      'DEBUG: Syllabus Total Estimated Time: ${syllabus.totalEstimatedTimeForSyllabus} minutes',
    );

    // Flatten all topics recursively into a list for scheduling
    List<TopicItem> allTopicItems = _flattenSyllabusToTopicItems(syllabus);

    // Filter topics with positive estimated time only
    List<TopicItem> topicsToSchedule = allTopicItems
        .where((item) => item.estimatedTime > 0)
        .map(
          (item) => TopicItem(
            unitName: item.unitName,
            topicObject: item.topicObject,
            estimatedTime: item.estimatedTime,
            importance: item.importance,
            difficulty: item.difficulty,
          ),
        )
        .toList();

    print(
      'DEBUG: Topics to Schedule (after filtering zero-time): ${topicsToSchedule.length}',
    );
    for (var item in topicsToSchedule) {
      print(
        'DEBUG: - Topic: ${item.topicObject.topic}, Time: ${item.estimatedTime}',
      );
    }

    List<StudySession> sessions = [];

    // Start scheduling from today or tomorrow if after 8PM
    DateTime currentDate = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    if (DateTime.now().hour >= 20) {
      currentDate = currentDate.add(const Duration(days: 1));
    }

    int topicIndex = 0;

    // Schedule for each day until deadline inclusive
    while (currentDate.isBefore(deadline.add(const Duration(days: 1)))) {
      print('DEBUG: Scheduling for date: ${currentDate.toLocal()}');

      int dailyTopicsScheduledMinutes = 0;
      int currentDayTotalMinutesScheduled = 0;
      DateTime currentSessionStartTime = DateTime(
        currentDate.year,
        currentDate.month,
        currentDate.day,
        dailyStudyStartTime.hour,
        dailyStudyStartTime.minute,
      );

      List<StudySession> sessionsForCurrentDay = [];

      // Schedule topic sessions with breaks between them
      while (topicIndex < topicsToSchedule.length &&
          dailyTopicsScheduledMinutes < minutesPerDayForTopics) {
        TopicItem currentTopicItem = topicsToSchedule[topicIndex];

        int timeToAllocate = min(
          currentTopicItem.estimatedTime,
          minutesPerDayForTopics - dailyTopicsScheduledMinutes,
        );

        if (timeToAllocate <= 0) {
          // This topic is fully scheduled; move to next
          topicIndex++;
          continue;
        }

        // Add topic session
        StudySession topicSession = StudySession(
          unitName: currentTopicItem.unitName,
          topic: currentTopicItem.topicObject,
          allocatedTimeMinutes: timeToAllocate,
          scheduledDate: currentDate,
          isRevision: false,
          isBreak: false,
          scheduledStartTime: currentSessionStartTime
              .toLocal()
              .toString()
              .substring(11, 16),
        );

        sessionsForCurrentDay.add(topicSession);

        // Update times
        currentSessionStartTime = currentSessionStartTime.add(
          Duration(minutes: timeToAllocate),
        );
        dailyTopicsScheduledMinutes += timeToAllocate;
        currentDayTotalMinutesScheduled += timeToAllocate;

        currentTopicItem.estimatedTime -= timeToAllocate;
        if (currentTopicItem.estimatedTime <= 0) {
          topicIndex++;
        }

        // Add break session after topic if enough time remains for break + revision
        if (breakMinutes > 0 &&
            (currentDayTotalMinutesScheduled +
                    breakMinutes +
                    revisionMinutesPerDay) <=
                (minutesPerDayForTopics + revisionMinutesPerDay)) {
          StudySession breakSession = StudySession(
            unitName: 'Break',
            topic: null,
            allocatedTimeMinutes: breakMinutes,
            scheduledDate: currentDate,
            isRevision: false,
            isBreak: true,
            scheduledStartTime: currentSessionStartTime
                .toLocal()
                .toString()
                .substring(11, 16),
          );
          sessionsForCurrentDay.add(breakSession);
          currentSessionStartTime = currentSessionStartTime.add(
            Duration(minutes: breakMinutes),
          );
          currentDayTotalMinutesScheduled += breakMinutes;
          print('DEBUG: Added $breakMinutes min break after topic.');
        } else {
          print(
            'DEBUG: Skipping break due to insufficient remaining daily minutes for break + revision.',
          );
        }
      }

      // Add a revision session at the end of the day's plan if revisionMinutesPerDay > 0 and enough time
      if (revisionMinutesPerDay > 0) {
        if ((currentDayTotalMinutesScheduled + revisionMinutesPerDay) <=
            (minutesPerDayForTopics + revisionMinutesPerDay)) {
          StudySession revisionSession = StudySession(
            unitName: 'General Revision',
            topic: null,
            allocatedTimeMinutes: revisionMinutesPerDay,
            scheduledDate: currentDate,
            isRevision: true,
            isBreak: false,
            scheduledStartTime: currentSessionStartTime
                .toLocal()
                .toString()
                .substring(11, 16),
          );
          sessionsForCurrentDay.add(revisionSession);
          currentSessionStartTime = currentSessionStartTime.add(
            Duration(minutes: revisionMinutesPerDay),
          );
          currentDayTotalMinutesScheduled += revisionMinutesPerDay;
          print(
            'DEBUG: Added revision session of $revisionMinutesPerDay mins at day end.',
          );
        } else {
          print('DEBUG: Insufficient time to add revision session at day end.');
        }
      }

      sessions.addAll(sessionsForCurrentDay);

      // Move to next day
      currentDate = currentDate.add(const Duration(days: 1));

      // Break loop if all topics scheduled and no further revision or breaks needed
      if (topicIndex >= topicsToSchedule.length &&
          revisionMinutesPerDay == 0 &&
          breakMinutes == 0) {
        break;
      }
    }

    // Collect uncovered topics if any remain
    List<Topic> uncoveredTopics = [];
    if (topicIndex < topicsToSchedule.length) {
      uncoveredTopics = [
        for (; topicIndex < topicsToSchedule.length; topicIndex++)
          topicsToSchedule[topicIndex].topicObject,
      ];
    }

    // Debug summary
    final int totalScheduledMinutes = sessions.fold(
      0,
      (sum, s) => sum + s.allocatedTimeMinutes,
    );
    final int totalRevisionMinutes = sessions
        .where((s) => s.isRevision)
        .fold(0, (sum, s) => sum + s.allocatedTimeMinutes);
    final int totalBreakMinutes = sessions
        .where((s) => s.isBreak)
        .fold(0, (sum, s) => sum + s.allocatedTimeMinutes);

    print('DEBUG: Generated Study Plan sessions: ${sessions.length}');
    print('DEBUG: Total Scheduled Minutes: $totalScheduledMinutes');
    print('DEBUG: Total Revision Minutes: $totalRevisionMinutes');
    print('DEBUG: Total Break Minutes: $totalBreakMinutes');
    print('DEBUG: Uncovered Topics Count: ${uncoveredTopics.length}');
    print('DEBUG: --- Study Plan Generation Finished ---');

    return StudyPlan(
      planTitle: planTitle,
      totalAllocatedTimeMinutesUserCommitment:
          totalAllocatedTimeMinutesUserCommitment,
      deadline: deadline,
      sessions: sessions,
      totalRevisionTimeMinutes: totalRevisionMinutes,
      uncoveredTopics: uncoveredTopics,
    );
  }

  // Helper: Flatten syllabus units and topics recursively into a flat list of TopicItems
  static List<TopicItem> _flattenSyllabusToTopicItems(
    SyllabusAnalysisResponse syllabus,
  ) {
    List<TopicItem> flatList = [];
    for (var unit in syllabus.units) {
      _addTopicsRecursively(unit.topics, unit.unitName, flatList);
    }
    return flatList;
  }

  static void _addTopicsRecursively(
    List<Topic> topics,
    String currentUnitName,
    List<TopicItem> flatList,
  ) {
    for (var topic in topics) {
      flatList.add(
        TopicItem(
          unitName: currentUnitName,
          topicObject: topic,
          estimatedTime: topic.estimatedTime,
          importance: topic.importance,
          difficulty: topic.difficulty,
        ),
      );
      if (topic.subtopics.isNotEmpty) {
        _addTopicsRecursively(topic.subtopics, currentUnitName, flatList);
      }
    }
  }
}

/// Helper class representing a topic with mutable estimated time for scheduling.
class TopicItem {
  final String unitName;
  final Topic topicObject;
  int estimatedTime; // Mutable remaining time to be scheduled
  final int importance;
  final int difficulty;

  TopicItem({
    required this.unitName,
    required this.topicObject,
    required this.estimatedTime,
    required this.importance,
    required this.difficulty,
  });
}
