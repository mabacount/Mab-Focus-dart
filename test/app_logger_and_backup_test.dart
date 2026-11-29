import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mab_focus/core/app_logger.dart';
import 'package:mab_focus/services/backup_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('AppLogger', () {
    setUp(() {
      AppLogger.resetForTest();
    });

    test('records info/warn/error entries and caps recentEntries at 100', () {
      for (int i = 0; i < 120; i++) {
        AppLogger.info('TestTag', 'msg $i');
      }
      expect(AppLogger.recentEntries.length, 100);
      expect(AppLogger.recentEntries.first.message, 'msg 20');
      expect(AppLogger.recentEntries.last.message, 'msg 119');

      AppLogger.warn('WarnTag', 'warning msg', 'minor');
      AppLogger.error('ErrTag', 'error msg', StateError('boom'));

      expect(AppLogger.recentEntries.last.level, LogLevel.error);
      expect(AppLogger.recentEntries.last.tag, 'ErrTag');
      expect(AppLogger.recentEntries.last.error.toString(), contains('boom'));
    });

    test('writes log entries to file when initialized', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('mab_focus_logger_test_');
      addTearDown(() async {
        AppLogger.resetForTest();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await AppLogger.init(tempDir.path);
      AppLogger.info('Boot', 'Logger ready');
      AppLogger.error('DB', 'Query failed', Exception('locked'));

      final logFile = File(p.join(tempDir.path, 'mab_focus.log'));
      expect(await logFile.exists(), isTrue);
      final contents = await logFile.readAsString();
      expect(contents, contains('[INFO][Boot] Logger ready'));
      expect(contents, contains('[ERROR][DB] Query failed'));
    });
  });

  group('BackupService', () {
    late Directory tempDir;
    late File sourceDb;
    late String backupDir;

    setUp(() async {
      AppLogger.resetForTest();
      tempDir =
          await Directory.systemTemp.createTemp('mab_focus_backup_test_');
      sourceDb = File(p.join(tempDir.path, 'mab_focus_v3.db'));
      await sourceDb.writeAsString('SQLITE_DUMMY_DATA_V1');
      backupDir = p.join(tempDir.path, 'backups');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('creates snapshot, enforces rolling maxBackups, and restores',
        () async {
      for (int i = 0; i < 5; i++) {
        await sourceDb.writeAsString('SQLITE_DATA_$i');
        final path = await BackupService.createSnapshot(
          reason: 'step_$i',
          dbPathOverride: sourceDb.path,
          backupDirOverride: backupDir,
          maxBackups: 3,
        );
        expect(path, isNotNull);
        expect(await File(path!).exists(), isTrue);
      }

      final backups = await BackupService.listBackups(
        backupDirOverride: backupDir,
      );
      expect(backups.length, 3);
      expect(await backups.first.readAsString(), 'SQLITE_DATA_4');

      // Mutate source DB and restore from latest backup
      await sourceDb.writeAsString('CORRUPTED');
      final restored = await BackupService.restoreFromBackup(
        backups.first.path,
        targetDbPathOverride: sourceDb.path,
      );
      expect(restored, isTrue);
      expect(await sourceDb.readAsString(), 'SQLITE_DATA_4');
    });

    test('returns null if source DB does not exist', () async {
      final path = await BackupService.createSnapshot(
        dbPathOverride: p.join(tempDir.path, 'missing.db'),
        backupDirOverride: backupDir,
      );
      expect(path, isNull);
    });
  });
}
