import 'dart:convert';
import 'dart:io';

class RestartDiagnostics {
  const RestartDiagnostics({this.path, this.enabled = true});

  const RestartDiagnostics.disabled()
      : path = null,
        enabled = false;

  final String? path;
  final bool enabled;

  String get logPath {
    final override = path?.trim();
    if (override != null && override.isNotEmpty) {
      return override;
    }
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return '$home/Library/Logs/FollowCodex/restart.log';
    }
    return '${Directory.systemTemp.path}/FollowCodex/restart.log';
  }

  Future<void> record(
    String event, [
    Map<String, Object?> fields = const {},
  ]) {
    if (!enabled) {
      return Future<void>.value();
    }
    final entry = <String, Object?>{
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'event': event,
      ...fields,
    };
    try {
      final file = File(logPath);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        '${jsonEncode(entry)}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Diagnostics must never interrupt the restart workflow.
    }
    return Future<void>.value();
  }
}
