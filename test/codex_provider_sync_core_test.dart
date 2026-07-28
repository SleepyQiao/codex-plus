import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_provider_sync_core.dart';

void main() {
  test('status reports config session sqlite backup and encrypted counts',
      () async {
    final home = await _createCodexHome();
    addTearDown(() => home.delete(recursive: true));
    await _writeConfig(home, provider: 'OpenAI');
    await _writeRollout(
      home,
      scope: 'sessions',
      name: 'rollout-active.jsonl',
      provider: 'DeepSeek',
      body: '{"type":"event","payload":{"encrypted_content":"secret"}}\n',
    );
    await _writeRollout(
      home,
      scope: 'archived_sessions',
      name: 'rollout-archived.jsonl',
      provider: 'OpenAI',
    );
    _writeSqlite(home, [
      ('DeepSeek', 0),
      ('OpenAI', 1),
    ]);

    final service = CodexProviderSyncCore(codexHome: home.path);
    final status = await service.status();

    expect(status.currentProvider, 'OpenAI');
    expect(status.configuredProviders, ['DeepSeek', 'OpenAI', 'openai']);
    expect(status.rolloutCounts['sessions'], {'DeepSeek': 1});
    expect(status.rolloutCounts['archived_sessions'], {'OpenAI': 1});
    expect(status.encryptedContentCounts['sessions'], {'DeepSeek': 1});
    expect(status.sqliteCounts?['sessions'], {'DeepSeek': 1});
    expect(status.sqliteCounts?['archived_sessions'], {'OpenAI': 1});
    expect(status.backupSummary.count, 0);
    expect(service.renderStatus(status), contains('Current provider: OpenAI'));
  });

  test('sync backs up rollout metadata and updates sqlite provider', () async {
    final home = await _createCodexHome();
    addTearDown(() => home.delete(recursive: true));
    await _writeConfig(home, provider: 'OpenAI');
    final rollout = await _writeRollout(
      home,
      scope: 'sessions',
      name: 'rollout-active.jsonl',
      provider: 'DeepSeek',
      body: '{"type":"event","payload":{"message":"kept"}}\n',
    );
    final originalModified = await rollout.lastModified();
    _writeSqlite(home, [
      ('DeepSeek', 0),
      ('OpenAI', 1),
    ]);

    final service = CodexProviderSyncCore(codexHome: home.path);
    final result = await service.sync();

    expect(result.targetProvider, 'OpenAI');
    expect(result.changedSessionFiles, 1);
    expect(result.sqliteRowsUpdated, 1);
    expect(Directory(result.backupDir).existsSync(), isTrue);
    expect(
        File('${result.backupDir}${Platform.pathSeparator}metadata.json')
            .existsSync(),
        isTrue);

    final lines = await rollout.readAsLines();
    final meta = jsonDecode(lines.first) as Map<String, dynamic>;
    expect(
      (meta['payload'] as Map<String, dynamic>)['model_provider'],
      'OpenAI',
    );
    expect(lines.last, '{"type":"event","payload":{"message":"kept"}}');
    expect(await rollout.lastModified(), originalModified);
    expect(_sqliteProviders(home), ['OpenAI:0', 'OpenAI:1']);
  });

  test('status scans encrypted markers without decoding rollout bodies',
      () async {
    final home = await _createCodexHome();
    addTearDown(() => home.delete(recursive: true));
    await _writeConfig(home, provider: 'OpenAI');
    await _writeRolloutBytes(
      home,
      scope: 'sessions',
      name: 'rollout-binary.jsonl',
      provider: 'OpenAI',
      bodyBytes: [
        0xff,
        ...utf8.encode('{"payload":{"encrypted_content":"secret"}}\n'),
      ],
    );

    final status = await CodexProviderSyncCore(codexHome: home.path).status();

    expect(status.rolloutCounts['sessions'], {'OpenAI': 1});
    expect(status.encryptedContentCounts['sessions'], {'OpenAI': 1});
  });

  test('sync preserves non UTF-8 rollout bodies when updating provider',
      () async {
    final home = await _createCodexHome();
    addTearDown(() => home.delete(recursive: true));
    await _writeConfig(home, provider: 'OpenAI');
    final rollout = await _writeRolloutBytes(
      home,
      scope: 'sessions',
      name: 'rollout-binary.jsonl',
      provider: 'DeepSeek',
      bodyBytes: [0xff, 0xfe, ...utf8.encode('body stays untouched\n')],
    );
    _writeSqlite(home, [('DeepSeek', 0)]);

    final result = await CodexProviderSyncCore(codexHome: home.path).sync();

    expect(result.changedSessionFiles, 1);
    expect(await _readRolloutProvider(rollout), 'OpenAI');
    final bytes = await rollout.readAsBytes();
    expect(bytes.contains(0xff), isTrue);
    expect(bytes.contains(0xfe), isTrue);
  });

  test('switch restores config when sqlite update fails', () async {
    final home = await _createCodexHome();
    addTearDown(() => home.delete(recursive: true));
    await _writeConfig(home, provider: 'OpenAI');
    await _writeRollout(
      home,
      scope: 'sessions',
      name: 'rollout-active.jsonl',
      provider: 'OpenAI',
    );
    await File('${home.path}${Platform.pathSeparator}state_5.sqlite')
        .writeAsString('not sqlite');

    final service = CodexProviderSyncCore(codexHome: home.path);

    expect(
      () => service.switchProvider('DeepSeek'),
      throwsA(isA<CodexProviderSyncException>()),
    );
    expect(
        await File('${home.path}${Platform.pathSeparator}config.toml')
            .readAsString(),
        contains('model_provider = "OpenAI"'));
  });

  test('restore and prune backups operate only on managed backups', () async {
    final home = await _createCodexHome();
    addTearDown(() => home.delete(recursive: true));
    await _writeConfig(home, provider: 'OpenAI');
    final rollout = await _writeRollout(
      home,
      scope: 'sessions',
      name: 'rollout-active.jsonl',
      provider: 'DeepSeek',
    );
    _writeSqlite(home, [('DeepSeek', 0)]);

    final service = CodexProviderSyncCore(codexHome: home.path);
    final sync = await service.sync();
    await File('${home.path}${Platform.pathSeparator}config.toml')
        .writeAsString('model_provider = "DeepSeek"\n');
    await _replaceRolloutProvider(rollout, 'DeepSeek');
    _writeSqlite(home, [('DeepSeek', 0)]);

    await service.restore(sync.backupDir);

    expect(
        await File('${home.path}${Platform.pathSeparator}config.toml')
            .readAsString(),
        contains('model_provider = "OpenAI"'));
    expect(await _readRolloutProvider(rollout), 'DeepSeek');
    expect(_sqliteProviders(home), ['DeepSeek:0']);

    final second = await service.sync();
    final prune = await service.pruneBackups(1);
    expect(prune.remainingCount, 1);
    expect(Directory(second.backupDir).existsSync(), isTrue);
    expect(Directory(sync.backupDir).existsSync(), isFalse);
  });
}

Future<Directory> _createCodexHome() async {
  final home = await Directory.systemTemp.createTemp('follow_codex_home_');
  await Directory('${home.path}${Platform.pathSeparator}sessions')
      .create(recursive: true);
  await Directory('${home.path}${Platform.pathSeparator}archived_sessions')
      .create(recursive: true);
  return home;
}

Future<void> _writeConfig(Directory home, {required String provider}) async {
  await File('${home.path}${Platform.pathSeparator}config.toml')
      .writeAsString('model_provider = "$provider"\n'
          '\n'
          '[model_providers.OpenAI]\n'
          'name = "OpenAI"\n'
          '\n'
          '[model_providers.DeepSeek]\n'
          'name = "DeepSeek"\n');
}

Future<File> _writeRollout(
  Directory home, {
  required String scope,
  required String name,
  required String provider,
  String body = '',
}) async {
  final file = File(
      '${home.path}${Platform.pathSeparator}$scope${Platform.pathSeparator}$name');
  await file.parent.create(recursive: true);
  final meta = {
    'type': 'session_meta',
    'payload': {
      'id': name,
      'model_provider': provider,
    },
  };
  await file.writeAsString('${jsonEncode(meta)}\n$body');
  final modified = DateTime(2026, 1, 2, 3, 4, 5);
  await file.setLastModified(modified);
  return file;
}

Future<File> _writeRolloutBytes(
  Directory home, {
  required String scope,
  required String name,
  required String provider,
  required List<int> bodyBytes,
}) async {
  final file = File(
      '${home.path}${Platform.pathSeparator}$scope${Platform.pathSeparator}$name');
  await file.parent.create(recursive: true);
  final meta = {
    'type': 'session_meta',
    'payload': {
      'id': name,
      'model_provider': provider,
    },
  };
  await file.writeAsBytes([
    ...utf8.encode('${jsonEncode(meta)}\n'),
    ...bodyBytes,
  ]);
  final modified = DateTime(2026, 1, 2, 3, 4, 5);
  await file.setLastModified(modified);
  return file;
}

void _writeSqlite(Directory home, List<(String, int)> rows) {
  final dbPath = '${home.path}${Platform.pathSeparator}state_5.sqlite';
  if (File(dbPath).existsSync()) {
    File(dbPath).deleteSync();
  }
  final db = CodexSyncSqliteDatabase.open(dbPath);
  try {
    db.execute('CREATE TABLE threads (model_provider TEXT, archived INTEGER)');
    for (final row in rows) {
      db.execute(
        'INSERT INTO threads (model_provider, archived) VALUES (?, ?)',
        [row.$1, row.$2],
      );
    }
  } finally {
    db.close();
  }
}

List<String> _sqliteProviders(Directory home) {
  final db = CodexSyncSqliteDatabase.open(
    '${home.path}${Platform.pathSeparator}state_5.sqlite',
  );
  try {
    return db
        .select(
            'SELECT model_provider, archived FROM threads ORDER BY archived')
        .map((row) => '${row['model_provider']}:${row['archived']}')
        .toList();
  } finally {
    db.close();
  }
}

Future<String> _readRolloutProvider(File file) async {
  final bytes = await file.readAsBytes();
  final newline = bytes.indexOf(10);
  final firstLine = utf8.decode(bytes.sublist(0, newline));
  final meta = jsonDecode(firstLine) as Map<String, dynamic>;
  return (meta['payload'] as Map<String, dynamic>)['model_provider'] as String;
}

Future<void> _replaceRolloutProvider(File file, String provider) async {
  final lines = await file.readAsLines();
  final meta = jsonDecode(lines.first) as Map<String, dynamic>;
  (meta['payload'] as Map<String, dynamic>)['model_provider'] = provider;
  await file.writeAsString('${jsonEncode(meta)}\n${lines.skip(1).join('\n')}');
}
