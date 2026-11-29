import 'dart:io';
import 'package:path/path.dart' as p;
import '../core/app_logger.dart';
import 'database_service.dart';

/// سرویس پشتیبان‌گیری خودکار و چرخشی از پایگاه‌داده SQLite
class BackupService {
  BackupService._();

  static const int defaultMaxBackups = 7;
  static int _sequenceCounter = 0;

  /// ایجاد نسخه پشتیبان پیش از عملیات حساس یا مخرب (مانند حذف یا ادغام پروژه)
  static Future<String?> createSnapshot({
    String reason = '',
    String? dbPathOverride,
    String? backupDirOverride,
    int maxBackups = defaultMaxBackups,
  }) async {
    try {
      final dbPath =
          dbPathOverride ?? await DatabaseService.instance.getDatabaseFilePath();
      final sourceFile = File(dbPath);
      if (!await sourceFile.exists()) {
        AppLogger.warn('BackupService', 'Source DB not found at $dbPath');
        return null;
      }

      final backupDirPath =
          backupDirOverride ?? p.join(p.dirname(dbPath), 'backups');
      final backupDir = Directory(backupDirPath);
      if (!await backupDir.exists()) {
        await backupDir.create(recursive: true);
      }

      final now = DateTime.now();
      final stamp =
          '${now.year.toString().padLeft(4, '0')}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}'
          '${now.second.toString().padLeft(2, '0')}_'
          '${now.millisecond.toString().padLeft(3, '0')}_'
          '${(_sequenceCounter++ % 1000).toString().padLeft(3, '0')}';

      final safeReason = reason
          .trim()
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
          .replaceAll(RegExp(r'_+'), '_');
      final suffix = safeReason.isEmpty ? '' : '_$safeReason';
      final destPath = p.join(backupDirPath, 'mab_focus_$stamp$suffix.db');

      await sourceFile.copy(destPath);
      await _pruneOldBackups(backupDir, maxBackups: maxBackups);

      AppLogger.info('BackupService', 'Snapshot created: $destPath');
      return destPath;
    } catch (e, st) {
      AppLogger.error('BackupService', 'Failed to create snapshot', e, st);
      return null;
    }
  }

  /// فهرست فایل‌های پشتیبان موجود به ترتیب جدیدترین به قدیمی‌ترین
  static Future<List<File>> listBackups({String? backupDirOverride}) async {
    try {
      final String backupDirPath;
      if (backupDirOverride != null) {
        backupDirPath = backupDirOverride;
      } else {
        final dbDir =
            await DatabaseService.instance.getDatabaseDirectoryPath();
        backupDirPath = p.join(dbDir, 'backups');
      }

      final dir = Directory(backupDirPath);
      if (!await dir.exists()) return [];

      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => p.extension(f.path).toLowerCase() == '.db')
          .toList();

      files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
      return files;
    } catch (e, st) {
      AppLogger.error('BackupService', 'Failed to list backups', e, st);
      return [];
    }
  }

  /// بازیابی فایل پشتیبان به مسیر پایگاه‌داده اصلی
  static Future<bool> restoreFromBackup(
    String backupPath, {
    String? targetDbPathOverride,
  }) async {
    try {
      final backupFile = File(backupPath);
      if (!await backupFile.exists()) {
        AppLogger.warn(
            'BackupService', 'Backup file does not exist: $backupPath');
        return false;
      }
      final length = await backupFile.length();
      if (length == 0) {
        AppLogger.warn('BackupService', 'Backup file is empty: $backupPath');
        return false;
      }

      final targetPath = targetDbPathOverride ??
          await DatabaseService.instance.getDatabaseFilePath();
      final targetDir = Directory(p.dirname(targetPath));
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      await backupFile.copy(targetPath);
      AppLogger.info(
          'BackupService', 'Restored backup from $backupPath to $targetPath');
      return true;
    } catch (e, st) {
      AppLogger.error('BackupService', 'Failed to restore backup', e, st);
      return false;
    }
  }

  static Future<void> _pruneOldBackups(
    Directory backupDir, {
    required int maxBackups,
  }) async {
    if (maxBackups <= 0) return;
    final files = backupDir
        .listSync()
        .whereType<File>()
        .where((f) => p.extension(f.path).toLowerCase() == '.db')
        .toList();

    files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    if (files.length <= maxBackups) return;

    for (int i = maxBackups; i < files.length; i++) {
      try {
        await files[i].delete();
      } catch (e) {
        AppLogger.warn(
          'BackupService',
          'Could not delete old backup ${files[i].path}',
          e,
        );
      }
    }
  }
}
