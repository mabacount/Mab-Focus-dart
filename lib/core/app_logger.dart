import 'dart:collection';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

enum LogLevel { info, warn, error }

class LogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String tag;
  final String message;
  final Object? error;

  const LogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.error,
  });

  String formatLine() {
    final ts = timestamp.toIso8601String();
    final lvl = level.name.toUpperCase();
    final errPart = error != null ? ' | error=$error' : '';
    return '[$ts][$lvl][$tag] $message$errPart';
  }
}

/// سیستم لاگ ساختاریافته با بافر حافظه و فایل چرخشی (Rolling File Log)
class AppLogger {
  AppLogger._();

  static const int _maxRecentEntries = 100;
  static const int _maxLogFileBytes = 512 * 1024; // 512 KB

  static final ListQueue<LogEntry> _recentEntries =
      ListQueue<LogEntry>(_maxRecentEntries);
  static File? _logFile;

  static List<LogEntry> get recentEntries =>
      List<LogEntry>.unmodifiable(_recentEntries);

  /// مقداردهی اولیه مسیر فایل لاگ (در حالت تست نیازی به فراخوانی نیست)
  static Future<void> init(String logDirectoryPath) async {
    try {
      final dir = Directory(logDirectoryPath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _logFile = File(p.join(dir.path, 'mab_focus.log'));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AppLogger] Failed to initialize log file: $e');
      }
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _recentEntries.clear();
    _logFile = null;
  }

  static void info(String tag, String message) {
    _record(LogLevel.info, tag, message);
  }

  static void warn(String tag, String message, [Object? error]) {
    _record(LogLevel.warn, tag, message, error: error);
  }

  static void error(
    String tag,
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    _record(LogLevel.error, tag, message, error: error, stackTrace: stackTrace);
  }

  static void _record(
    LogLevel level,
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    final entry = LogEntry(
      timestamp: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      error: error,
    );

    if (_recentEntries.length >= _maxRecentEntries) {
      _recentEntries.removeFirst();
    }
    _recentEntries.addLast(entry);

    final formatted = entry.formatLine();
    if (kDebugMode) {
      debugPrint(formatted);
      if (stackTrace != null && level == LogLevel.error) {
        debugPrint(stackTrace.toString());
      }
    }

    _appendToFileSync(formatted, stackTrace);
  }

  static void _appendToFileSync(String line, StackTrace? stackTrace) {
    final file = _logFile;
    if (file == null) return;
    try {
      if (file.existsSync() && file.lengthSync() >= _maxLogFileBytes) {
        final rotated = File('${file.path}.1');
        if (rotated.existsSync()) {
          rotated.deleteSync();
        }
        file.renameSync(rotated.path);
      }
      final buffer = StringBuffer()..writeln(line);
      if (stackTrace != null) {
        buffer.writeln(stackTrace.toString());
      }
      file.writeAsStringSync(buffer.toString(), mode: FileMode.append);
    } catch (_) {
      // جلوگیری از حلقه بی‌نهایت خطا هنگام شکست نوشتن فایل لاگ
    }
  }
}
