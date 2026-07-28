import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_startup.dart';

void main() {
  test('starts codex from exe after auto sync when codex is not running',
      () async {
    final calls = <String>[];
    final delays = <Duration>[];
    final bootstrap = CodexStartupBootstrap(
      platform: CodexStartupPlatform.windows,
      isAutoSyncEnabled: () async => true,
      runProviderSync: () async {
        calls.add('built-in provider sync');
      },
      delay: (duration) {
        delays.add(duration);
        return Future<void>.value();
      },
      runProcess: (executable, arguments) async {
        calls.add('$executable ${arguments.join(' ')}');
        if (calls.length == 1) {
          return 0;
        }
        if (calls.length == 2) {
          return 1;
        }
        return 0;
      },
    );

    final result = await bootstrap.run();

    expect(result.state, CodexStartupState.startedCodex);
    expect(calls[0], contains('Get-AppxPackage -Name OpenAI.Codex'));
    expect(calls[1], contains('Get-Process'));
    expect(calls[2], 'built-in provider sync');
    expect(calls[3], contains('explorer.exe shell:AppsFolder'));
    expect(calls[3], contains(CodexStartupBootstrap.codexAppId));
    expect(delays, [const Duration(seconds: 5)]);
  });

  test('opens codex releases and stops toolbar when codex is missing',
      () async {
    final calls = <String>[];
    final bootstrap = CodexStartupBootstrap(
      platform: CodexStartupPlatform.windows,
      isAutoSyncEnabled: () async => true,
      runProviderSync: () async {
        calls.add('built-in provider sync');
      },
      delay: (_) => Future<void>.value(),
      runProcess: (executable, arguments) async {
        calls.add('$executable ${arguments.join(' ')}');
        if (calls.length == 1) {
          return 1;
        }
        return 0;
      },
    );

    final result = await bootstrap.run();

    expect(result.state, CodexStartupState.codexMissing);
    expect(calls[0], contains('Get-AppxPackage -Name OpenAI.Codex'));
    expect(calls[1], contains('MessageBox'));
    expect(calls[2], contains(CodexStartupBootstrap.codexReleasesUrl));
    expect(calls.where((call) => call == 'built-in provider sync'), isEmpty);
    expect(
      calls.any((call) => call.contains(CodexStartupBootstrap.codexAppId)),
      isFalse,
    );
  });

  test('runs toolbar directly when codex is already running', () async {
    final calls = <String>[];
    final bootstrap = CodexStartupBootstrap(
      platform: CodexStartupPlatform.windows,
      isAutoSyncEnabled: () async => true,
      runProviderSync: () async {
        calls.add('built-in provider sync');
      },
      delay: (_) => Future<void>.value(),
      runProcess: (executable, arguments) async {
        calls.add('$executable ${arguments.join(' ')}');
        return 0;
      },
    );

    final result = await bootstrap.run();

    expect(result.state, CodexStartupState.codexAlreadyRunning);
    expect(calls.length, 2);
    expect(calls.where((call) => call == 'built-in provider sync'), isEmpty);
  });
}
