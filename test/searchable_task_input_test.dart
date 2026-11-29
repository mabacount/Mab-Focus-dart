import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mab_focus/models/outcome_item.dart';
import 'package:mab_focus/models/pomodoro_state.dart';
import 'package:mab_focus/models/time_record.dart';
import 'package:mab_focus/providers/app_state_provider.dart';
import 'package:mab_focus/services/database_service.dart';
import 'package:mab_focus/services/music_player_service.dart';
import 'package:mab_focus/ui/shared/searchable_task_input.dart';
import 'package:mab_focus/ui/widget_mode/quick_task_sheet.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    TestWidgetsFlutterBinding.ensureInitialized();
    const audioChannels = [
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
    ];
    for (final ch in audioChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        final args = call.arguments;
        if (call.method == 'create' && args is Map) {
          final playerId = args['playerId'] as String?;
          if (playerId != null) {
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(
              MethodChannel('xyz.luan/audioplayers/events/$playerId'),
              (c) async => null,
            );
          }
        }
        return null;
      },
    );
  });

  tearDown(() {
    DatabaseService.instance.resetForTest();
  });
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

  testWidgets(
      'QuickTaskSheet keeps sheet open on search selection so user can choose از قبل تا به حال or از حالا به بعد',
      (tester) async {
    final (db, provider) = (await tester.runAsync(() async {
      final d = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (db, v) => DatabaseService.instance.createSchemaV5(db, v),
        ),
      );
      DatabaseService.instance.setTestDatabase(d);
      await DatabaseService.instance.insertOutcome(OutcomeItem(
        id: 'o_search',
        realm: AppRealm.work,
        title: 'کار جستجو شده',
      ));
      await DatabaseService.instance.insertTimeRecord(TimeRecord(
        id: 'rec_prev',
        realm: AppRealm.work,
        clockMode: ClockType.pomodoro,
        titleSnapshot: 'کار قبلی',
        isUntitledDraft: false,
        startTime: DateTime.now().subtract(const Duration(minutes: 5)),
      ));
      final p = AppStateProvider(isTestMode: true);
      await p.initialize();
      await p.toggleQuickMenuExpanded(true);
      return (d, p);
    }))!;

    addTearDown(() async {
      provider.dispose();
      DatabaseService.instance.resetForTest();
      await tester.runAsync(() => db.close());
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStateProvider>.value(value: provider),
          ChangeNotifierProvider<MusicPlayerService>.value(
              value: MusicPlayerService.instance),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 600,
              child: QuickTaskSheet(),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Tap search field, search for 'جستجو', and tap the result
    await tester.tap(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextField), 'جستجو');
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('کار جستجو شده').last);
    await tester.pump(const Duration(milliseconds: 200));

    // Sheet must remain open and active record must NOT have switched yet
    expect(provider.isQuickMenuExpanded, isTrue);
    expect(find.byType(QuickTaskSheet), findsOneWidget);
    expect(provider.activeRecord?.titleSnapshot, 'کار قبلی');

    // Now tap "از حالا به بعد"
    await tester.ensureVisible(find.text('از حالا به بعد'));
    await tester.tap(find.text('از حالا به بعد'));
    for (int i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      if (!provider.isQuickMenuExpanded &&
          provider.activeRecord?.titleSnapshot == 'کار جستجو شده') {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 200));

    expect(provider.isQuickMenuExpanded, isFalse);
    expect(provider.activeRecord?.titleSnapshot, 'کار جستجو شده');
  });
}
