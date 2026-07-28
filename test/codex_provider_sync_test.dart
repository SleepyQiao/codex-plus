import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_provider_sync.dart';

void main() {
  test('auto sync settings default off and persist enabled state', () async {
    final tempDir = await Directory.systemTemp.createTemp('provider_sync_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CodexProviderSyncSettingsStore(
      path: '${tempDir.path}\\provider-sync-enabled.txt',
    );

    expect(await store.readEnabled(), isFalse);

    await store.writeEnabled(true);
    expect(await store.readEnabled(), isTrue);

    await store.writeEnabled(false);
    expect(await store.readEnabled(), isFalse);
  });

  test('runner executes codex-provider sync through injectable process runner',
      () async {
    final calls = <List<String>>[];
    final runner = CodexProviderSyncRunner(
      runProcess: (executable, arguments) async {
        calls.add([executable, ...arguments]);
        return const CodexProviderCommandResult(
          exitCode: 0,
          stdout: 'synced ok',
          stderr: '',
        );
      },
    );

    final result = await runner.sync();

    expect(result.success, isTrue);
    expect(result.displayText, 'synced ok');
    expect(calls, [
      ['codex-provider', 'sync'],
    ]);
  });

  test('runner uses built in core when a core implementation is provided',
      () async {
    const runner = CodexProviderSyncRunner(
      core: _FakeProviderSyncCore(
        statusText: 'Current provider: OpenAI',
        syncText: 'Synced provider: OpenAI',
      ),
    );

    final status = await runner.status();
    final sync = await runner.sync();

    expect(status.success, isTrue);
    expect(status.displayText, 'Current provider: OpenAI');
    expect(sync.success, isTrue);
    expect(sync.displayText, 'Synced provider: OpenAI');
  });

  test('parses provider status summary from codex-provider status output', () {
    const output = '''
Codex 主目录: C:\\Users\\Administrator\\.codex
当前 provider: OpenAI
已配置的 provider: DeepSeek, GLM, OpenAI, Qwen, openai
备份数量: 5 个（共 14.1 MB）
备份根目录: C:\\Users\\Administrator\\.codex\\backups_state\\provider-sync

会话文件分布:
  活跃会话: OpenAI: 44 个
  归档会话: OpenAI: 6 个
  加密内容（活跃）: OpenAI: 23 个
  加密内容（归档）: （无）

SQLite 数据库状态:
  活跃会话: OpenAI: 44 个
  归档会话: OpenAI: 6 个
''';

    final status = CodexProviderStatus.parse(output);

    expect(status.currentProvider, 'OpenAI');
    expect(status.configuredProviders,
        ['DeepSeek', 'GLM', 'OpenAI', 'Qwen', 'openai']);
    expect(status.sessionDistributions, [
      const CodexProviderDistribution('活跃会话', 'OpenAI: 44 个'),
      const CodexProviderDistribution('归档会话', 'OpenAI: 6 个'),
    ]);
    expect(status.sqliteDistributions, [
      const CodexProviderDistribution('活跃会话', 'OpenAI: 44 个'),
      const CodexProviderDistribution('归档会话', 'OpenAI: 6 个'),
    ]);
  });
}

class _FakeProviderSyncCore implements CodexProviderSyncCoreAdapter {
  const _FakeProviderSyncCore({
    required this.statusText,
    required this.syncText,
  });

  final String statusText;
  final String syncText;

  @override
  Future<String> statusTextOutput() async => statusText;

  @override
  Future<String> syncTextOutput() async => syncText;
}
