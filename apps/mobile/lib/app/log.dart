import 'dart:developer' as developer;

/// One log format across the app (ARCHITECTURE.md §7).
/// Never log user content: file paths, project names, media, text.
enum LogLevel { error, warning, info, debug }

abstract final class Log {
  static LogLevel level = LogLevel.info;

  static void error(
    String area,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) => _write(LogLevel.error, area, message, error, stack);
  static void warning(String area, String message) =>
      _write(LogLevel.warning, area, message);
  static void info(String area, String message) =>
      _write(LogLevel.info, area, message);
  static void debug(String area, String message) =>
      _write(LogLevel.debug, area, message);

  static void _write(
    LogLevel l,
    String area,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) {
    if (l.index > level.index) return;
    developer.log(
      message,
      name: 'evolion.$area',
      level: switch (l) {
        LogLevel.error => 1000,
        LogLevel.warning => 900,
        LogLevel.info => 800,
        LogLevel.debug => 500,
      },
      error: error,
      stackTrace: stack,
    );
  }
}
