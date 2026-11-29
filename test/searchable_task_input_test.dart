import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mab_focus/models/outcome_item.dart';
import 'package:mab_focus/models/pomodoro_state.dart';
import 'package:mab_focus/models/time_record.dart';
import 'package:mab_focus/ui/shared/searchable_task_input.dart';

void main() {
  testWidgets(
      'SearchableTaskInput selects open/completed/historical items on tap even inside LTR parent',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    OutcomeItem? selectedOutcome;
    TimeRecord? selectedHistory;

    final openOutcome = OutcomeItem(
      id: 'o1',
      realm: AppRealm.work,
      title: 'نوشتن صورت جلسه هفته قبل',
      isCompleted: false,
    );
    final completedOutcome = OutcomeItem(
      id: 'o2',
      realm: AppRealm.life,
      title: 'ورزش صبحگاهی روزانه',
      isCompleted: true,
    );
    final historicalRecord = TimeRecord(
      id: 'r1',
      realm: AppRealm.work,
      clockMode: ClockType.pomodoro,
      titleSnapshot: 'بازبینی گزارش مالی',
      isUntitledDraft: false,
      startTime: DateTime(2026, 11, 28, 9, 0),
      endTime: DateTime(2026, 11, 28, 9, 25),
      durationSeconds: 1500,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.ltr,
          child: Scaffold(
            body: SizedBox(
              width: 320,
              child: SearchableTaskInput(
                controller: controller,
                openOutcomes: [openOutcome],
                completedOutcomes: [completedOutcome],
                historicalRecords: [historicalRecord],
                onSelectOutcome: (o) => selectedOutcome = o,
                onSelectHistoricalRecord: (r) => selectedHistory = r,
              ),
            ),
          ),
        ),
      ),
    );

    // 1. Focus and search for open outcome, then tap it
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'صورت جلسه');
    await tester.pumpAndSettle();

    expect(find.text('نوشتن صورت جلسه هفته قبل'), findsOneWidget);
    await tester.tap(find.text('نوشتن صورت جلسه هفته قبل'));
    await tester.pumpAndSettle();

    expect(selectedOutcome?.id, 'o1');

    // 2. Focus and search for completed outcome, then tap it
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ورزش');
    await tester.pumpAndSettle();

    expect(find.text('ورزش صبحگاهی روزانه'), findsOneWidget);
    await tester.tap(find.text('ورزش صبحگاهی روزانه'));
    await tester.pumpAndSettle();

    expect(selectedOutcome?.id, 'o2');

    // 3. Focus and search for historical record, then tap it
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'گزارش مالی');
    await tester.pumpAndSettle();

    expect(find.text('بازبینی گزارش مالی'), findsOneWidget);
    await tester.tap(find.text('بازبینی گزارش مالی'));
    await tester.pumpAndSettle();

    expect(selectedHistory?.id, 'r1');

    // 4. Verify TextField enforces RTL textDirection and has a ScrollController
    final tf = tester.widget<TextField>(find.byType(TextField));
    expect(tf.textDirection, TextDirection.rtl);
    expect(tf.scrollController, isNotNull);
  });
}
