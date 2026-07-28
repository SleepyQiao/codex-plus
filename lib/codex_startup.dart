import 'dart:io';

import 'codex_provider_sync.dart';

typedef CodexStartupProcessRunner = Future<int> Function(
  String executable,
  List<String> arguments,
);

typedef CodexStartupDelay = Future<void> Function(Duration duration);

enum CodexStartupPlatform {
  windows,
  other,
}

enum CodexStartupState {
  skipped,
  codexMissing,
  codexAlreadyRunning,
  startedCodex,
}

class CodexStartupResult {
  const CodexStartupResult(this.state);

  final CodexStartupState state;
}

class CodexStartupBootstrap {
  const CodexStartupBootstrap({
    CodexStartupPlatform? platform,
    Future<bool> Function()? isAutoSyncEnabled,
    Future<void> Function()? runProviderSync,
    CodexStartupProcessRunner? runProcess,
    CodexStartupDelay? delay,
  })  : _platform = platform,
        _isAutoSyncEnabled = isAutoSyncEnabled,
        _runProviderSync = runProviderSync,
        _runProcess = runProcess,
        _delay = delay;

  static const codexReleasesUrl = 'https://github.com/openai/codex/releases';
  static const codexAppId = 'OpenAI.Codex_2p2nqsd0c76g0!App';

  final CodexStartupPlatform? _platform;
  final Future<bool> Function()? _isAutoSyncEnabled;
  final Future<void> Function()? _runProviderSync;
  final CodexStartupProcessRunner? _runProcess;
  final CodexStartupDelay? _delay;

  Future<CodexStartupResult> run() async {
    if ((_platform ?? _currentPlatform()) != CodexStartupPlatform.windows) {
      return const CodexStartupResult(CodexStartupState.skipped);
    }

    final runProcess = _runProcess ?? _defaultRunProcess;
    if (!await _isCodexInstalled(runProcess)) {
      await _showMissingCodexPrompt(runProcess);
      await runProcess('explorer.exe', [codexReleasesUrl]);
      return const CodexStartupResult(CodexStartupState.codexMissing);
    }

    if (await _isCodexRunning(runProcess)) {
      return const CodexStartupResult(CodexStartupState.codexAlreadyRunning);
    }

    if (await (_isAutoSyncEnabled?.call() ??
        CodexProviderSyncSettingsStore().readEnabled())) {
      await (_runProviderSync?.call() ??
          const CodexProviderSyncRunner().sync().then((result) {
            if (!result.success) {
              throw Exception(result.displayText);
            }
          }));
    }

    await runProcess('explorer.exe', ['shell:AppsFolder\\$codexAppId']);
    await (_delay ?? Future<void>.delayed)(const Duration(seconds: 5));
    return const CodexStartupResult(CodexStartupState.startedCodex);
  }

  static CodexStartupPlatform _currentPlatform() {
    return Platform.isWindows
        ? CodexStartupPlatform.windows
        : CodexStartupPlatform.other;
  }

  static Future<bool> _isCodexInstalled(
    CodexStartupProcessRunner runProcess,
  ) async {
    final exitCode = await runProcess(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        'if (Get-AppxPackage -Name OpenAI.Codex -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }',
      ],
    );
    return exitCode == 0;
  }

  static Future<bool> _isCodexRunning(
    CodexStartupProcessRunner runProcess,
  ) async {
    final exitCode = await runProcess(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        r'$p = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like "*codex*" -and $_.ProcessName -notlike "*follow_codex*" -and $_.ProcessName -notlike "*codex-provider*" }; if ($p) { exit 0 } else { exit 1 }',
      ],
    );
    return exitCode == 0;
  }

  static Future<void> _showMissingCodexPrompt(
    CodexStartupProcessRunner runProcess,
  ) async {
    await runProcess(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        r'Add-Type -AssemblyName PresentationFramework; [System.Windows.MessageBox]::Show("Codex is not installed. The download page will open now.", "FollowCodex") | Out-Null',
      ],
    );
  }

  static Future<int> _defaultRunProcess(
    String executable,
    List<String> arguments,
  ) async {
    final result = await Process.run(
      executable,
      arguments,
      runInShell: true,
    );
    return result.exitCode;
  }
}
