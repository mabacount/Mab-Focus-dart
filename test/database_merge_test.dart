import 'package:flutter_test/flutter_test.dart';
import 'package:mab_focus/models/outcome_item.dart';
import 'package:mab_focus/models/pomodoro_state.dart';
import 'package:mab_focus/models/project_node.dart';
import 'package:mab_focus/models/scheduled_block.dart';
import 'package:mab_focus/models/session_note.dart';
import 'package:mab_focus/models/time_record.dart';
import 'package:mab_focus/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  tearDown(() {
    DatabaseService.instance.resetForTest();
  });

  Future<Database> openInMemoryV5Db() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await DatabaseService.instance.createSchemaV5(db, 5);
    DatabaseService.instance.setTestDatabase(db);
    return db;
  }

  group('DatabaseService mergeProject & pagination', () {
    test('mergeProject transfers all entities and re-parents direct children',
        () async {
      final db = await openInMemoryV5Db();
      addTearDown(() => db.close());

      final svc = DatabaseService.instance;
      await svc.insertProject(ProjectNode(
        id: 'src',
        realm: AppRealm.work,
        name: 'Source',
      ));
      await svc.insertProject(ProjectNode(
        id: 'dst',
        realm: AppRealm.work,
        name: 'Target',
      ));
      await svc.insertProject(ProjectNode(
        id: 'child',
        realm: AppRealm.work,
        parentId: 'src',
        name: 'Child of Source',
      ));

      await svc.insertOutcome(OutcomeItem(
        id: 'o1',
        realm: AppRealm.work,
        projectId: 'src',
        title: 'Outcome 1',
      ));
      await svc.insertTimeRecord(TimeRecord(
        id: 'tr1',
        realm: AppRealm.work,
        clockMode: ClockType.pomodoro,
        projectId: 'src',
        titleSnapshot: 'Work 1',
        isUntitledDraft: false,
        startTime: DateTime(2026, 11, 28, 10, 0),
        endTime: DateTime(2026, 11, 28, 10, 25),
        durationSeconds: 1500,
      ));
      await svc.insertSessionNote(SessionNote(
        id: 'sn1',
        realm: AppRealm.work,
        projectId: 'src',
        content: 'Note 1',
      ));
      await svc.insertScheduledBlock(ScheduledBlock(
        id: 'sb1',
        realm: AppRealm.work,
        projectId: 'src',
        title: 'Block 1',
        startTime: DateTime(2026, 11, 28, 14, 0),
        endTime: DateTime(2026, 11, 28, 15, 0),
      ));

      await svc.mergeProject('src', 'dst');

      expect(await svc.getProjectById('src'), isNull);
      final child = await svc.getProjectById('child');
      expect(child?.parentId, 'dst');

      final outcomes = await svc.getOutcomes();
      expect(outcomes.single.projectId, 'dst');

      final records = await svc.getAllTimeRecords();
      expect(records.single.projectId, 'dst');

      final notes = await svc.getAllSessionNotes();
      expect(notes.single.projectId, 'dst');

      final blocks = await svc.getScheduledBlocksInRange(
        DateTime(2026, 11, 28, 0, 0),
        DateTime(2026, 11, 29, 0, 0),
      );
      expect(blocks.single.projectId, 'dst');
    });

    test('getTimeRecordsPaged returns ordered slices', () async {
      final db = await openInMemoryV5Db();
      addTearDown(() => db.close());

      final svc = DatabaseService.instance;
      for (int i = 0; i < 5; i++) {
        await svc.insertTimeRecord(TimeRecord(
          id: 'tr_$i',
          realm: AppRealm.work,
          clockMode: ClockType.pomodoro,
          titleSnapshot: 'Task $i',
          isUntitledDraft: false,
          startTime: DateTime(2026, 11, 28, 8 + i, 0),
          endTime: DateTime(2026, 11, 28, 8 + i, 25),
          durationSeconds: 1500,
        ));
      }

      final page1 = await svc.getTimeRecordsPaged(offset: 0, limit: 2);
      final page2 = await svc.getTimeRecordsPaged(offset: 2, limit: 2);

      expect(page1.map((e) => e.id).toList(), ['tr_4', 'tr_3']);
      expect(page2.map((e) => e.id).toList(), ['tr_2', 'tr_1']);
    });
  });
}
