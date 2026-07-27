import 'dart:io';

import 'codex_provider_sync.dart';

typedef CodexStartupProcessRunner = Future<int> Function(
  String executable,
  List<String> arguments,
);

typedef CodexStartupDelay = Future<void> Function(Duration duration);

enum CodexStartupPlatform {
  windows,
  macos,
  other,
}

enum CodexStartupState {
  skipped,
  chatgptMissing,
  codexAlreadyRunning,
  startedChatGPT,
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

  static const chatgptAppId = 'OpenAI.ChatGPT_2p2nqsd0c76g0!App';
  static const macosChatGPTBundleIds = <String>[
    'com.openai.chat',
    'com.openai.chatgpt',
    // Current installations may still expose the historical bundle id.
    'com.openai.codex',
    'com.lencx.chatgpt',
  ];
  static const macosChatGPTAppPaths = <String>[
    '/Applications/ChatGPT.app',
    '/Applications/Codex.app',
  ];

  final CodexStartupPlatform? _platform;
  final Future<bool> Function()? _isAutoSyncEnabled;
  final Future<void> Function()? _runProviderSync;
  final CodexStartupProcessRunner? _runProcess;
  final CodexStartupDelay? _delay;

  Future<CodexStartupResult> run() async {
    final platform = _platform ?? _currentPlatform();
    if (platform == CodexStartupPlatform.other) {
      return const CodexStartupResult(CodexStartupState.skipped);
    }

    final runProcess = _runProcess ?? _defaultRunProcess;
    if (platform == CodexStartupPlatform.macos) {
      return _runMacos(runProcess);
    }

    if (!await _isChatGPTInstalled(runProcess)) {
      await _showMissingChatGPTPrompt(runProcess);
      return const CodexStartupResult(CodexStartupState.chatgptMissing);
    }

    if (await _isChatGPTRunning(runProcess)) {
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

    await runProcess('explorer.exe', [
      'shell:AppsFolder\\$chatgptAppId',
    ]);
    await (_delay ?? Future<void>.delayed)(const Duration(seconds: 5));
    return const CodexStartupResult(CodexStartupState.startedChatGPT);
  }

  Future<CodexStartupResult> _runMacos(
    CodexStartupProcessRunner runProcess,
  ) async {
    if (await _isMacosChatGPTRunning(runProcess)) {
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

    final started = await openMacosChatGPT(runProcess);
    if (!started) {
      return const CodexStartupResult(CodexStartupState.chatgptMissing);
    }
    await (_delay ?? Future<void>.delayed)(const Duration(seconds: 5));
    return const CodexStartupResult(CodexStartupState.startedChatGPT);
  }

  static CodexStartupPlatform _currentPlatform() {
    if (Platform.isWindows) {
      return CodexStartupPlatform.windows;
    }
    if (Platform.isMacOS) {
      return CodexStartupPlatform.macos;
    }
    return CodexStartupPlatform.other;
  }

  static Future<bool> _isChatGPTInstalled(
    CodexStartupProcessRunner runProcess,
  ) async {
    final exitCode = await runProcess(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        "if (Get-AppxPackage | Where-Object { \$_.Name -match 'ChatGPT|Codex' }) { exit 0 } else { exit 1 }",
      ],
    );
    return exitCode == 0;
  }

  static Future<bool> _isMacosChatGPTRunning(
    CodexStartupProcessRunner runProcess,
  ) async {
    final exitCode = await runProcess(
      'pgrep',
      [
        '-if',
        r'/(ChatGPT|Codex)\.app/Contents/MacOS/(ChatGPT|Codex)$',
      ],
    );
    return exitCode == 0;
  }

  static Future<bool> openMacosChatGPT(
    CodexStartupProcessRunner runProcess,
  ) async {
    for (final bundleId in macosChatGPTBundleIds) {
      if (await runProcess('open', ['-b', bundleId]) == 0) {
        return true;
      }
    }
    if (await runProcess('open', ['-a', 'ChatGPT']) == 0) {
      return true;
    }
    for (final appPath in macosChatGPTAppPaths) {
      if (await runProcess('open', [appPath]) == 0) {
        return true;
      }
    }
    return false;
  }

  static Future<bool> _isChatGPTRunning(
    CodexStartupProcessRunner runProcess,
  ) async {
    final exitCode = await runProcess(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        r'$p = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match "^(ChatGPT|Codex)$" -and $_.ProcessName -notlike "*follow_codex*" }; if ($p) { exit 0 } else { exit 1 }',
      ],
    );
    return exitCode == 0;
  }

  static Future<void> _showMissingChatGPTPrompt(
    CodexStartupProcessRunner runProcess,
  ) async {
    await runProcess(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        r'Add-Type -AssemblyName PresentationFramework; [System.Windows.MessageBox]::Show("ChatGPT is not installed or could not be found.", "FollowCodex") | Out-Null',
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
