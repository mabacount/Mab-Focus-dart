import 'package:flutter_test/flutter_test.dart';
import 'package:mab_focus/models/outcome_item.dart';
import 'package:mab_focus/models/pomodoro_state.dart';
import 'package:mab_focus/models/project_node.dart';
import 'package:mab_focus/models/time_record.dart';
import 'package:mab_focus/services/reporting_service.dart';

void main() {
  group('ReportingService.calculateReport', () {
    final parent = ProjectNode(
      id: 'p_parent',
      realm: AppRealm.work,
      name: 'Parent',
      hourlyRate: 100.0,
    );
    final child = ProjectNode(
      id: 'p_child',
      realm: AppRealm.work,
      parentId: 'p_parent',
      name: 'Child',
      hourlyRate: 0.0, // inherits 100.0 from parent
    );
    final other = ProjectNode(
      id: 'p_other',
      realm: AppRealm.life,
      name: 'Life Project',
    );
    final projects = [parent, child, other];

    test('clips record overlapping rangeStart and rangeEnd accurately', () {
      final rec = TimeRecord(
        id: 'r1',
        realm: AppRealm.work,
        clockMode: ClockType.pomodoro,
        projectId: 'p_parent',
        titleSnapshot: 'Boundary Task',
        isUntitledDraft: false,
        startTime: DateTime(2026, 11, 28, 9, 30),
        endTime: DateTime(2026, 11, 28, 11, 30),
        durationSeconds: 7200,
      );

      final report = ReportingService.calculateReport(
        records: [rec],
        projects: projects,
        outcomes: const [],
        rangeStart: DateTime(2026, 11, 28, 10, 0),
        rangeEnd: DateTime(2026, 11, 28, 11, 0),
      );

      expect(report.isInvalidRange, isFalse);
      expect(report.totalRecordCount, 1);
      expect(report.totalDurationSeconds, 3600);
      expect(report.filteredRecords.first.isClipped, isTrue);
      expect(report.totalEstimatedRevenue, closeTo(100.0, 0.01));
    });

    test('does not double-count when both parent and child are selected', () {
      final rParent = TimeRecord(
        id: 'r_p',
        realm: AppRealm.work,
        clockMode: ClockType.pomodoro,
        projectId: 'p_parent',
        titleSnapshot: 'Parent Work',
        isUntitledDraft: false,
        startTime: DateTime(2026, 11, 28, 10, 0),
        endTime: DateTime(2026, 11, 28, 11, 0),
        durationSeconds: 3600,
      );
      final rChild = TimeRecord(
        id: 'r_c',
        realm: AppRealm.work,
        clockMode: ClockType.pomodoro,
        projectId: 'p_child',
        titleSnapshot: 'Child Work',
        isUntitledDraft: false,
        startTime: DateTime(2026, 11, 28, 11, 0),
        endTime: DateTime(2026, 11, 28, 11, 30),
        durationSeconds: 1800,
      );

      final report = ReportingService.calculateReport(
        records: [rParent, rChild],
        projects: projects,
        outcomes: const [],
        selectedProjectIds: {'p_parent', 'p_child'},
        includeDescendants: true,
      );

      expect(report.totalRecordCount, 2);
      expect(report.totalDurationSeconds, 5400); // 3600 + 1800, no double count
      expect(report.totalEstimatedRevenue, closeTo(150.0, 0.01));
    });

    test('uses activeRecordElapsedSeconds for currently running record', () {
      final activeRec = TimeRecord(
        id: 'r_active',
        realm: AppRealm.work,
        clockMode: ClockType.stopwatch,
        outcomeId: 'o1',
        titleSnapshot: 'Old Title',
        isUntitledDraft: false,
        startTime: DateTime(2026, 11, 28, 12, 0),
        endTime: null,
        durationSeconds: 0,
      );
      final outcome = OutcomeItem(
        id: 'o1',
        realm: AppRealm.work,
        projectId: 'p_child',
        title: 'Live Outcome',
      );

      final report = ReportingService.calculateReport(
        records: [activeRec],
        projects: projects,
        outcomes: [outcome],
        activeRecordId: 'r_active',
        activeRecordElapsedSeconds: 1800,
      );

      expect(report.totalDurationSeconds, 1800);
      expect(report.filteredRecords.first.isActive, isTrue);
      expect(report.filteredRecords.first.resolvedTitle, 'Live Outcome');
      expect(report.filteredRecords.first.effectiveHourlyRate, 100.0);
    });

    test('returns empty report and flags invalid range when start > end', () {
      final report = ReportingService.calculateReport(
        records: const [],
        projects: projects,
        outcomes: const [],
        rangeStart: DateTime(2026, 11, 29),
        rangeEnd: DateTime(2026, 11, 28),
      );

      expect(report.isInvalidRange, isTrue);
      expect(report.totalRecordCount, 0);
      expect(report.totalDurationSeconds, 0);
    });
  });
}
