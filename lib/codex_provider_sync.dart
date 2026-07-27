import 'dart:async';
import 'dart:io';

import 'codex_provider_sync_core.dart';

typedef CodexProviderProcessRunner = Future<CodexProviderCommandResult>
    Function(String executable, List<String> arguments);

abstract class CodexProviderSyncCoreAdapter {
  Future<String> statusTextOutput();

  Future<String> syncTextOutput();
}

class CodexProviderCommandResult {
  const CodexProviderCommandResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get success => exitCode == 0;

  String get displayText {
    final parts = [
      if (stdout.trim().isNotEmpty) stdout.trim(),
      if (stderr.trim().isNotEmpty) stderr.trim(),
    ];
    return parts.isEmpty
        ? 'Command finished with exit code $exitCode.'
        : parts.join('\n');
  }
}

class CodexProviderSyncRunner {
  const CodexProviderSyncRunner({
    CodexProviderProcessRunner? runProcess,
    CodexProviderSyncCoreAdapter? core,
  })  : _runProcess = runProcess,
        _core = core;

  final CodexProviderProcessRunner? _runProcess;
  final CodexProviderSyncCoreAdapter? _core;

  Future<CodexProviderCommandResult> status() async {
    final runProcess = _runProcess;
    if (runProcess != null) {
      return runProcess('codex-provider', ['status']);
    }
    try {
      return CodexProviderCommandResult(
        exitCode: 0,
        stdout: await (_core ?? const CodexProviderSyncCoreBridge())
            .statusTextOutput(),
        stderr: '',
      );
    } catch (error) {
      return CodexProviderCommandResult(
        exitCode: 1,
        stdout: '',
        stderr: error.toString(),
      );
    }
  }

  Future<CodexProviderCommandResult> sync() async {
    final runProcess = _runProcess;
    if (runProcess != null) {
      return runProcess('codex-provider', ['sync']);
    }
    try {
      return CodexProviderCommandResult(
        exitCode: 0,
        stdout: await (_core ?? const CodexProviderSyncCoreBridge())
            .syncTextOutput(),
        stderr: '',
      );
    } catch (error) {
      return CodexProviderCommandResult(
        exitCode: 1,
        stdout: '',
        stderr: error.toString(),
      );
    }
  }
}

class CodexProviderSyncCoreBridge implements CodexProviderSyncCoreAdapter {
  const CodexProviderSyncCoreBridge({this.codexHome});

  final String? codexHome;

  @override
  Future<String> statusTextOutput() async {
    final core = CodexProviderSyncCore(codexHome: codexHome);
    return core.renderStatus(await core.status());
  }

  @override
  Future<String> syncTextOutput() async {
    final result = await CodexProviderSyncCore(codexHome: codexHome).sync();
    return [
      'Synced provider: ${result.targetProvider}',
      'Codex home: ${result.codexHome}',
      'Backup dir: ${result.backupDir}',
      'Updated session files: ${result.changedSessionFiles}',
      'Updated SQLite rows: ${result.sqliteRowsUpdated}',
    ].join('\n');
  }
}

class CodexProviderDistribution {
  const CodexProviderDistribution(this.label, this.value);

  final String label;
  final String value;

  @override
  bool operator ==(Object other) {
    return other is CodexProviderDistribution &&
        other.label == label &&
        other.value == value;
  }

  @override
  int get hashCode => Object.hash(label, value);
}

class CodexProviderStatus {
  const CodexProviderStatus({
    required this.rawText,
    required this.currentProvider,
    required this.configuredProviders,
    required this.sessionDistributions,
    required this.sqliteDistributions,
    this.error,
  });

  final String rawText;
  final String currentProvider;
  final List<String> configuredProviders;
  final List<CodexProviderDistribution> sessionDistributions;
  final List<CodexProviderDistribution> sqliteDistributions;
  final String? error;

  bool get hasError => error != null && error!.trim().isNotEmpty;

  static CodexProviderStatus parse(String output, {String? error}) {
    final lines = output.split(RegExp(r'\r?\n'));
    return CodexProviderStatus(
      rawText: output,
      currentProvider: _readValue(lines, '当前 provider') ?? 'Unknown',
      configuredProviders: (_readValue(lines, '已配置的 provider') ?? '')
          .split(',')
          .map((provider) => provider.trim())
          .where((provider) => provider.isNotEmpty)
          .toList(),
      sessionDistributions: _readSection(lines, '会话文件分布'),
      sqliteDistributions: _readSection(lines, 'SQLite 数据库状态'),
      error: error,
    );
  }

  static String? _readValue(List<String> lines, String label) {
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('$label:')) {
        return trimmed.substring(label.length + 1).trim();
      }
    }
    return null;
  }

  static List<CodexProviderDistribution> _readSection(
    List<String> lines,
    String title,
  ) {
    final values = <CodexProviderDistribution>[];
    var inSection = false;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        if (inSection) {
          break;
        }
        continue;
      }
      if (trimmed == '$title:') {
        inSection = true;
        continue;
      }
      if (!inSection) {
        continue;
      }
      if (!line.startsWith(' ') && trimmed.endsWith(':')) {
        break;
      }
      final colon = trimmed.indexOf(':');
      if (colon <= 0) {
        continue;
      }
      if (trimmed.startsWith('加密内容')) {
        continue;
      }
      values.add(
        CodexProviderDistribution(
          trimmed.substring(0, colon).trim(),
          trimmed.substring(colon + 1).trim(),
        ),
      );
    }
    return values;
  }
}

class CodexProviderSyncSettingsStore {
  CodexProviderSyncSettingsStore({
    String? path,
    Map<String, String>? environment,
  })  : _environment = environment ?? Platform.environment,
        path = path ?? _defaultPath(environment ?? Platform.environment);

  final String path;
  final Map<String, String> _environment;

  Future<bool> readEnabled() async {
    final file = File(path);
    if (!await file.exists()) {
      return false;
    }
    final content = (await file.readAsString()).trim().toLowerCase();
    return content == '1' || content == 'true' || content == 'on';
  }

  Future<void> writeEnabled(bool enabled) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(enabled ? '1' : '0', flush: true);
  }

  static String _defaultPath(Map<String, String> environment) {
    final home = environment['HOME'];
    if (Platform.isMacOS && home != null && home.trim().isNotEmpty) {
      final applicationSupport = _joinPath(
        _joinPath(home.trim(), 'Library'),
        'Application Support',
      );
      return _joinPath(
        _joinPath(applicationSupport, 'FollowCodex'),
        'provider-sync-enabled.txt',
      );
    }
    final appData = environment['APPDATA'];
    if (appData != null && appData.trim().isNotEmpty) {
      return _joinPath(
        _joinPath(appData.trim(), 'FollowCodex'),
        'provider-sync-enabled.txt',
      );
    }
    final userProfile = environment['USERPROFILE'];
    if (userProfile != null && userProfile.trim().isNotEmpty) {
      return _joinPath(
        _joinPath(userProfile.trim(), '.follow_codex'),
        'provider-sync-enabled.txt',
      );
    }
    return _joinPath(
      _joinPath(Directory.systemTemp.path, 'FollowCodex'),
      'provider-sync-enabled.txt',
    );
  }

  static String _joinPath(String parent, String child) {
    final normalized = parent.endsWith(r'\') || parent.endsWith('/')
        ? parent.substring(0, parent.length - 1)
        : parent;
    final separator =
        normalized.contains(r'\') || RegExp(r'^[A-Za-z]:').hasMatch(normalized)
            ? r'\'
            : Platform.pathSeparator;
    return '$normalized$separator$child';
  }

  @override
  String toString() {
    return 'CodexProviderSyncSettingsStore(path: $path, appData: ${_environment['APPDATA'] ?? ''})';
  }
}
