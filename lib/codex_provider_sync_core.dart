import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

const _defaultProvider = 'openai';
const _dbFileName = 'state_5.sqlite';
const _backupNamespace = 'provider-sync';
const _defaultKeepCount = 5;
const _sessionDirs = ['sessions', 'archived_sessions'];
const _encryptedContentMarker = 'encrypted_content';
const _encryptedContentScanBytes = 64 * 1024;

class CodexProviderSyncException implements Exception {
  const CodexProviderSyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CodexProviderBackupSummary {
  const CodexProviderBackupSummary({
    required this.count,
    required this.totalBytes,
  });

  final int count;
  final int totalBytes;
}

class CodexProviderSyncStatus {
  const CodexProviderSyncStatus({
    required this.codexHome,
    required this.currentProvider,
    required this.currentProviderImplicit,
    required this.configuredProviders,
    required this.rolloutCounts,
    required this.encryptedContentCounts,
    required this.sqliteCounts,
    required this.backupRoot,
    required this.backupSummary,
  });

  final String codexHome;
  final String currentProvider;
  final bool currentProviderImplicit;
  final List<String> configuredProviders;
  final Map<String, Map<String, int>> rolloutCounts;
  final Map<String, Map<String, int>> encryptedContentCounts;
  final Map<String, Map<String, int>>? sqliteCounts;
  final String backupRoot;
  final CodexProviderBackupSummary backupSummary;
}

class CodexProviderSyncResult {
  const CodexProviderSyncResult({
    required this.codexHome,
    required this.targetProvider,
    required this.backupDir,
    required this.changedSessionFiles,
    required this.sqliteRowsUpdated,
  });

  final String codexHome;
  final String targetProvider;
  final String backupDir;
  final int changedSessionFiles;
  final int sqliteRowsUpdated;
}

class CodexProviderPruneResult {
  const CodexProviderPruneResult({
    required this.backupRoot,
    required this.deletedCount,
    required this.remainingCount,
    required this.freedBytes,
  });

  final String backupRoot;
  final int deletedCount;
  final int remainingCount;
  final int freedBytes;
}

class CodexProviderSyncCore {
  CodexProviderSyncCore({String? codexHome})
      : codexHome = _normalizeCodexHome(codexHome);

  final String codexHome;

  String get backupRoot =>
      '$codexHome${Platform.pathSeparator}backups_state${Platform.pathSeparator}$_backupNamespace';

  Future<CodexProviderSyncStatus> status() async {
    await _ensureCodexHome();
    final configText = await _readConfigText();
    final current = _readCurrentProvider(configText);
    final session = await _collectSessionChanges('__status_only__');
    return CodexProviderSyncStatus(
      codexHome: codexHome,
      currentProvider: current.provider,
      currentProviderImplicit: current.implicit,
      configuredProviders: _listConfiguredProviderIds(configText),
      rolloutCounts: _summarizeCounts(session.providerCounts),
      encryptedContentCounts: _summarizeCounts(session.encryptedCounts),
      sqliteCounts: _readSqliteCounts(),
      backupRoot: backupRoot,
      backupSummary: await _backupSummary(),
    );
  }

  String renderStatus(CodexProviderSyncStatus status) {
    return [
      'Codex home: ${status.codexHome}',
      'Current provider: ${status.currentProvider}${status.currentProviderImplicit ? ' (implicit default)' : ''}',
      'Configured providers: ${status.configuredProviders.join(', ')}',
      'Backups: ${status.backupSummary.count} (${_formatBytes(status.backupSummary.totalBytes)})',
      'Backup root: ${status.backupRoot}',
      '',
      'Session files:',
      '  Active sessions: ${_formatCounts(status.rolloutCounts['sessions'])}',
      '  Archived sessions: ${_formatCounts(status.rolloutCounts['archived_sessions'])}',
      '  Encrypted active content: ${_formatCounts(status.encryptedContentCounts['sessions'])}',
      '  Encrypted archived content: ${_formatCounts(status.encryptedContentCounts['archived_sessions'])}',
      '',
      'SQLite database status:',
      if (status.sqliteCounts == null)
        '  state_5.sqlite not found'
      else ...[
        '  Active sessions: ${_formatCounts(status.sqliteCounts!['sessions'])}',
        '  Archived sessions: ${_formatCounts(status.sqliteCounts!['archived_sessions'])}',
      ],
    ].join('\n');
  }

  Future<CodexProviderSyncResult> sync({
    String? provider,
    int keepCount = _defaultKeepCount,
    String? configBackupText,
  }) async {
    if (keepCount < 1) {
      throw const CodexProviderSyncException('keepCount must be at least 1.');
    }
    await _ensureCodexHome();
    final release = await _acquireLock('sync');
    try {
      final configText = await _readConfigText();
      final targetProvider =
          provider ?? _readCurrentProvider(configText).provider;
      final collected = await _collectSessionChanges(targetProvider);
      _assertSqliteWritable();
      final backupDir = await _createBackup(
        targetProvider: targetProvider,
        sessionChanges: collected.changes,
        configBackupText: configBackupText,
      );
      var applied = <_SessionChange>[];
      try {
        applied = await _applySessionChanges(collected.changes);
        await _updateBackupSessionManifest(backupDir, applied);
        final sqliteRows = _updateSqliteProvider(targetProvider);
        await pruneBackups(keepCount);
        return CodexProviderSyncResult(
          codexHome: codexHome,
          targetProvider: targetProvider,
          backupDir: backupDir,
          changedSessionFiles: applied.length,
          sqliteRowsUpdated: sqliteRows,
        );
      } catch (error) {
        await _restoreSessionChanges(applied);
        throw _wrap(error);
      }
    } finally {
      await release();
    }
  }

  Future<CodexProviderSyncResult> switchProvider(String provider) async {
    if (provider.trim().isEmpty) {
      throw const CodexProviderSyncException('Missing provider id.');
    }
    final original = await _readConfigText();
    if (!_listConfiguredProviderIds(original).contains(provider)) {
      throw CodexProviderSyncException(
          'Provider "$provider" is not configured.');
    }
    await _writeConfigText(_setRootProvider(original, provider));
    try {
      return await sync(provider: provider, configBackupText: original);
    } catch (error) {
      await _writeConfigText(original);
      throw _wrap(error);
    }
  }

  Future<void> restore(
    String backupDir, {
    bool restoreConfig = true,
    bool restoreDatabase = true,
    bool restoreSessions = true,
  }) async {
    final metadataFile = File(
      '$backupDir${Platform.pathSeparator}metadata.json',
    );
    final metadata =
        jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;
    if (metadata['namespace'] != _backupNamespace) {
      throw const CodexProviderSyncException('Backup is not managed.');
    }
    if (metadata['codexHome'] != codexHome) {
      throw CodexProviderSyncException(
        'Backup belongs to ${metadata['codexHome']}, not $codexHome.',
      );
    }
    final release = await _acquireLock('restore');
    try {
      if (restoreConfig) {
        await _copyIfPresent(
          '$backupDir${Platform.pathSeparator}config.toml',
          '$codexHome${Platform.pathSeparator}config.toml',
        );
      }
      if (restoreDatabase) {
        for (final suffix in ['', '-wal', '-shm']) {
          final fileName = '$_dbFileName$suffix';
          final source =
              '$backupDir${Platform.pathSeparator}db${Platform.pathSeparator}$fileName';
          final target = '$codexHome${Platform.pathSeparator}$fileName';
          if (!await File(source).exists()) {
            try {
              await File(target).delete();
            } catch (_) {}
          } else {
            await File(source).copy(target);
          }
        }
      }
      if (restoreSessions) {
        final manifestFile = File(
          '$backupDir${Platform.pathSeparator}session-meta-backup.json',
        );
        final manifest = jsonDecode(await manifestFile.readAsString())
            as Map<String, dynamic>;
        final files = (manifest['files'] as List<dynamic>? ?? []);
        await _restoreSessionChanges(
          files
              .map((file) => _SessionChange.fromManifest(
                    file as Map<String, dynamic>,
                  ))
              .toList(),
        );
      }
    } finally {
      await release();
    }
  }

  Future<CodexProviderPruneResult> pruneBackups(int keepCount) async {
    if (keepCount < 0) {
      throw const CodexProviderSyncException('keepCount must be non-negative.');
    }
    final dirs = await _managedBackupDirs();
    final toDelete = dirs.skip(keepCount).toList();
    var freed = 0;
    for (final dir in toDelete) {
      freed += await _directorySize(dir);
      await dir.delete(recursive: true);
    }
    return CodexProviderPruneResult(
      backupRoot: backupRoot,
      deletedCount: toDelete.length,
      remainingCount: dirs.length - toDelete.length,
      freedBytes: freed,
    );
  }

  Future<void> _ensureCodexHome() async {
    if (!await Directory(codexHome).exists()) {
      throw CodexProviderSyncException('Codex home does not exist: $codexHome');
    }
  }

  Future<String> _readConfigText() async {
    return File('$codexHome${Platform.pathSeparator}config.toml')
        .readAsString();
  }

  Future<void> _writeConfigText(String text) {
    return File('$codexHome${Platform.pathSeparator}config.toml')
        .writeAsString(text, flush: true);
  }

  Future<Future<void> Function()> _acquireLock(String label) async {
    final lockDir = Directory(
      '$codexHome${Platform.pathSeparator}tmp${Platform.pathSeparator}provider-sync.lock',
    );
    await lockDir.parent.create(recursive: true);
    try {
      await lockDir.create();
    } on FileSystemException {
      throw CodexProviderSyncException(
        'Lock already exists at ${lockDir.path}. Close Codex/App and retry.',
      );
    }
    await File('${lockDir.path}${Platform.pathSeparator}owner.json')
        .writeAsString(jsonEncode({
      'pid': pid,
      'startedAt': DateTime.now().toIso8601String(),
      'label': label,
    }));
    var released = false;
    return () async {
      if (released) {
        return;
      }
      released = true;
      try {
        await lockDir.delete(recursive: true);
      } catch (_) {}
    };
  }

  Future<_CollectedSessions> _collectSessionChanges(
      String targetProvider) async {
    final changes = <_SessionChange>[];
    final counts = _emptyCounts();
    final encryptedCounts = _emptyCounts();
    for (final scope in _sessionDirs) {
      final root = Directory('$codexHome${Platform.pathSeparator}$scope');
      if (!await root.exists()) {
        continue;
      }
      await for (final entity in root.list(recursive: true)) {
        if (entity is! File ||
            !entity.path
                .split(Platform.pathSeparator)
                .last
                .startsWith('rollout-') ||
            !entity.path.endsWith('.jsonl')) {
          continue;
        }
        final record = await _readFirstLineRecord(entity);
        final parsed = _parseSessionMeta(record.firstLine);
        if (parsed == null) {
          continue;
        }
        final payload = parsed['payload'] as Map<String, dynamic>;
        final currentProvider =
            (payload['model_provider'] as String?) ?? '(missing)';
        _increment(counts[scope]!, currentProvider);
        final hasEncryptedContent =
            record.firstLine.contains(_encryptedContentMarker) ||
                (targetProvider == '__status_only__' &&
                    await _filePrefixContainsBytes(
                      entity,
                      startOffset: record.offset,
                      marker: utf8.encode(_encryptedContentMarker),
                      maxBytes: _encryptedContentScanBytes,
                    ));
        if (hasEncryptedContent) {
          _increment(encryptedCounts[scope]!, currentProvider);
        }
        if (targetProvider != '__status_only__' &&
            payload['model_provider'] != targetProvider) {
          final stat = await entity.stat();
          payload['model_provider'] = targetProvider;
          changes.add(_SessionChange(
            path: entity.path,
            originalFirstLine: record.firstLine,
            originalSeparator: record.separator,
            originalOffset: record.offset,
            originalModified: stat.modified,
            updatedFirstLine: jsonEncode(parsed),
          ));
        }
      }
    }
    return _CollectedSessions(
      changes: changes,
      providerCounts: counts,
      encryptedCounts: encryptedCounts,
    );
  }

  Future<List<_SessionChange>> _applySessionChanges(
    List<_SessionChange> changes,
  ) async {
    final applied = <_SessionChange>[];
    for (final change in changes) {
      final file = File(change.path);
      final record = await _readFirstLineRecord(file);
      if (record.firstLine != change.originalFirstLine ||
          record.offset != change.originalOffset) {
        continue;
      }
      final bytes = await file.readAsBytes();
      final rest = bytes.sublist(change.originalOffset);
      await file.writeAsBytes([
        ...utf8.encode(change.updatedFirstLine),
        ...utf8.encode(change.originalSeparator),
        ...rest,
      ], flush: true);
      await file.setLastModified(change.originalModified);
      applied.add(change);
    }
    return applied;
  }

  Future<void> _restoreSessionChanges(List<_SessionChange> changes) async {
    for (final change in changes) {
      final file = File(change.path);
      if (!await file.exists()) {
        continue;
      }
      final record = await _readFirstLineRecord(file);
      final bytes = await file.readAsBytes();
      final rest = bytes.sublist(record.offset);
      await file.writeAsBytes([
        ...utf8.encode(change.originalFirstLine),
        ...utf8.encode(change.originalSeparator),
        ...rest,
      ], flush: true);
      await file.setLastModified(change.originalModified);
    }
  }

  Map<String, Map<String, int>>? _readSqliteCounts() {
    final dbPath = '$codexHome${Platform.pathSeparator}$_dbFileName';
    if (!File(dbPath).existsSync()) {
      return null;
    }
    final db = CodexSyncSqliteDatabase.open(dbPath);
    try {
      final rows = db.select('''
SELECT
  CASE WHEN model_provider IS NULL OR model_provider = '' THEN '(missing)' ELSE model_provider END AS model_provider,
  archived,
  COUNT(*) AS count
FROM threads
GROUP BY model_provider, archived
ORDER BY archived, model_provider
''');
      final result = _emptyCounts();
      for (final row in rows) {
        final bucket = (row['archived'] as int) == 0
            ? result['sessions']!
            : result['archived_sessions']!;
        bucket[row['model_provider'] as String] = row['count'] as int;
      }
      return result;
    } finally {
      db.close();
    }
  }

  void _assertSqliteWritable() {
    final dbPath = '$codexHome${Platform.pathSeparator}$_dbFileName';
    if (!File(dbPath).existsSync()) {
      return;
    }
    final db = CodexSyncSqliteDatabase.open(dbPath);
    try {
      db.execute('BEGIN IMMEDIATE');
      db.execute('ROLLBACK');
    } finally {
      db.close();
    }
  }

  int _updateSqliteProvider(String targetProvider) {
    final dbPath = '$codexHome${Platform.pathSeparator}$_dbFileName';
    if (!File(dbPath).existsSync()) {
      return 0;
    }
    final db = CodexSyncSqliteDatabase.open(dbPath);
    try {
      db.execute('BEGIN IMMEDIATE');
      db.execute(
        'UPDATE threads SET model_provider = ? WHERE COALESCE(model_provider, \'\') <> ?',
        [targetProvider, targetProvider],
      );
      final changes = db.changes();
      db.execute('COMMIT');
      return changes;
    } catch (error) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      throw _wrap(error);
    } finally {
      db.close();
    }
  }

  Future<String> _createBackup({
    required String targetProvider,
    required List<_SessionChange> sessionChanges,
    required String? configBackupText,
  }) async {
    final dir = Directory(
      '$backupRoot${Platform.pathSeparator}${DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'[-:.]'), '')}',
    );
    final dbDir = Directory('${dir.path}${Platform.pathSeparator}db');
    await dbDir.create(recursive: true);
    final dbFiles = <String>[];
    for (final suffix in ['', '-wal', '-shm']) {
      final name = '$_dbFileName$suffix';
      if (await _copyIfPresent(
        '$codexHome${Platform.pathSeparator}$name',
        '${dbDir.path}${Platform.pathSeparator}$name',
      )) {
        dbFiles.add(name);
      }
    }
    if (configBackupText != null) {
      await File('${dir.path}${Platform.pathSeparator}config.toml')
          .writeAsString(configBackupText);
    } else {
      await _copyIfPresent(
        '$codexHome${Platform.pathSeparator}config.toml',
        '${dir.path}${Platform.pathSeparator}config.toml',
      );
    }
    await _writeSessionManifest(dir.path, sessionChanges);
    await File('${dir.path}${Platform.pathSeparator}metadata.json')
        .writeAsString(jsonEncode({
      'version': 1,
      'namespace': _backupNamespace,
      'codexHome': codexHome,
      'targetProvider': targetProvider,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'dbFiles': dbFiles,
      'changedSessionFiles': sessionChanges.length,
    }));
    return dir.path;
  }

  Future<void> _updateBackupSessionManifest(
    String backupDir,
    List<_SessionChange> changes,
  ) {
    return _writeSessionManifest(backupDir, changes);
  }

  Future<void> _writeSessionManifest(
    String backupDir,
    List<_SessionChange> changes,
  ) {
    return File('$backupDir${Platform.pathSeparator}session-meta-backup.json')
        .writeAsString(jsonEncode({
      'version': 1,
      'namespace': _backupNamespace,
      'codexHome': codexHome,
      'files': changes.map((change) => change.toManifest()).toList(),
    }));
  }

  Future<CodexProviderBackupSummary> _backupSummary() async {
    final dirs = await _managedBackupDirs();
    var total = 0;
    for (final dir in dirs) {
      total += await _directorySize(dir);
    }
    return CodexProviderBackupSummary(count: dirs.length, totalBytes: total);
  }

  Future<List<Directory>> _managedBackupDirs() async {
    final root = Directory(backupRoot);
    if (!await root.exists()) {
      return [];
    }
    final dirs = <Directory>[];
    await for (final entity in root.list()) {
      if (entity is! Directory) {
        continue;
      }
      final metadata =
          File('${entity.path}${Platform.pathSeparator}metadata.json');
      if (!await metadata.exists()) {
        continue;
      }
      try {
        final json =
            jsonDecode(await metadata.readAsString()) as Map<String, dynamic>;
        if (json['namespace'] == _backupNamespace) {
          dirs.add(entity);
        }
      } catch (_) {}
    }
    dirs.sort((a, b) => b.path.compareTo(a.path));
    return dirs;
  }
}

class CodexSyncSqliteDatabase {
  CodexSyncSqliteDatabase._(this._db);

  final Pointer<Void> _db;

  static CodexSyncSqliteDatabase open(String path) {
    final dbOut = calloc<Pointer<Void>>();
    final pathPtr = path.toNativeUtf8();
    try {
      final rc = _sqlite.open(pathPtr.cast(), dbOut);
      if (rc != 0) {
        throw const CodexProviderSyncException(
            'Unable to open SQLite database.');
      }
      return CodexSyncSqliteDatabase._(dbOut.value);
    } finally {
      calloc.free(pathPtr);
      calloc.free(dbOut);
    }
  }

  void execute(String sql, [List<Object?> parameters = const []]) {
    final stmt = _prepare(sql);
    try {
      _bind(stmt, parameters);
      final rc = _sqlite.step(stmt);
      if (rc != _sqliteDone && rc != _sqliteRow) {
        throw _sqliteError();
      }
    } finally {
      _sqlite.finalize(stmt);
    }
  }

  List<Map<String, Object?>> select(
    String sql, [
    List<Object?> parameters = const [],
  ]) {
    final stmt = _prepare(sql);
    try {
      _bind(stmt, parameters);
      final rows = <Map<String, Object?>>[];
      while (true) {
        final rc = _sqlite.step(stmt);
        if (rc == _sqliteDone) {
          break;
        }
        if (rc != _sqliteRow) {
          throw _sqliteError();
        }
        final count = _sqlite.columnCount(stmt);
        final row = <String, Object?>{};
        for (var i = 0; i < count; i++) {
          final name = _sqlite.columnName(stmt, i).cast<Utf8>().toDartString();
          final type = _sqlite.columnType(stmt, i);
          row[name] = switch (type) {
            _sqliteInteger => _sqlite.columnInt64(stmt, i),
            _sqliteText =>
              _sqlite.columnText(stmt, i).cast<Utf8>().toDartString(),
            _ => null,
          };
        }
        rows.add(row);
      }
      return rows;
    } finally {
      _sqlite.finalize(stmt);
    }
  }

  int changes() => _sqlite.changes(_db);

  void close() {
    _sqlite.close(_db);
  }

  Pointer<Void> _prepare(String sql) {
    final stmtOut = calloc<Pointer<Void>>();
    final sqlPtr = sql.toNativeUtf8();
    try {
      final rc = _sqlite.prepare(_db, sqlPtr.cast(), -1, stmtOut, nullptr);
      if (rc != 0) {
        throw _sqliteError();
      }
      return stmtOut.value;
    } finally {
      calloc.free(sqlPtr);
      calloc.free(stmtOut);
    }
  }

  void _bind(Pointer<Void> stmt, List<Object?> parameters) {
    for (var i = 0; i < parameters.length; i++) {
      final index = i + 1;
      final value = parameters[i];
      final rc = switch (value) {
        String text => _bindText(stmt, index, text),
        int number => _sqlite.bindInt64(stmt, index, number),
        null => _sqlite.bindNull(stmt, index),
        _ => throw CodexProviderSyncException(
            'Unsupported SQLite parameter: $value',
          ),
      };
      if (rc != 0) {
        throw _sqliteError();
      }
    }
  }

  int _bindText(Pointer<Void> stmt, int index, String value) {
    final valuePtr = value.toNativeUtf8();
    try {
      return _sqlite.bindText(
        stmt,
        index,
        valuePtr.cast(),
        -1,
        _sqliteTransient,
      );
    } finally {
      calloc.free(valuePtr);
    }
  }

  CodexProviderSyncException _sqliteError() {
    final message = _sqlite.errmsg(_db).cast<Utf8>().toDartString();
    return CodexProviderSyncException(message);
  }
}

class _SqliteBindings {
  _SqliteBindings() : _lib = _openSqlite();

  final DynamicLibrary _lib;

  late final open = _lib.lookupFunction<
      Int32 Function(Pointer<Char>, Pointer<Pointer<Void>>),
      int Function(Pointer<Char>, Pointer<Pointer<Void>>)>(
    'sqlite3_open',
  );
  late final close = _lib.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_close');
  late final prepare = _lib.lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<Char>, Int32,
          Pointer<Pointer<Void>>, Pointer<Pointer<Char>>),
      int Function(Pointer<Void>, Pointer<Char>, int, Pointer<Pointer<Void>>,
          Pointer<Pointer<Char>>)>(
    'sqlite3_prepare_v2',
  );
  late final step = _lib.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_step');
  late final finalize = _lib.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_finalize');
  late final errmsg = _lib.lookupFunction<Pointer<Char> Function(Pointer<Void>),
      Pointer<Char> Function(Pointer<Void>)>('sqlite3_errmsg');
  late final bindText = _lib.lookupFunction<
      Int32 Function(Pointer<Void>, Int32, Pointer<Char>, Int32, Pointer<Void>),
      int Function(Pointer<Void>, int, Pointer<Char>, int, Pointer<Void>)>(
    'sqlite3_bind_text',
  );
  late final bindInt64 = _lib.lookupFunction<
      Int32 Function(Pointer<Void>, Int32, Int64),
      int Function(Pointer<Void>, int, int)>('sqlite3_bind_int64');
  late final bindNull = _lib.lookupFunction<
      Int32 Function(Pointer<Void>, Int32),
      int Function(Pointer<Void>, int)>('sqlite3_bind_null');
  late final columnCount = _lib.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_column_count');
  late final columnName = _lib.lookupFunction<
      Pointer<Char> Function(Pointer<Void>, Int32),
      Pointer<Char> Function(Pointer<Void>, int)>('sqlite3_column_name');
  late final columnType = _lib.lookupFunction<
      Int32 Function(Pointer<Void>, Int32),
      int Function(Pointer<Void>, int)>('sqlite3_column_type');
  late final columnInt64 = _lib.lookupFunction<
      Int64 Function(Pointer<Void>, Int32),
      int Function(Pointer<Void>, int)>('sqlite3_column_int64');
  late final columnText = _lib.lookupFunction<
      Pointer<UnsignedChar> Function(Pointer<Void>, Int32),
      Pointer<UnsignedChar> Function(
          Pointer<Void>, int)>('sqlite3_column_text');
  late final changes = _lib.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_changes');
}

final _sqlite = _SqliteBindings();

const _sqliteRow = 100;
const _sqliteDone = 101;
const _sqliteInteger = 1;
const _sqliteText = 3;
final _sqliteTransient = Pointer<Void>.fromAddress(-1);

DynamicLibrary _openSqlite() {
  if (Platform.isMacOS) {
    final candidates = [
      '/usr/lib/libsqlite3.dylib',
      'libsqlite3.dylib',
    ];
    for (final candidate in candidates) {
      try {
        return DynamicLibrary.open(candidate);
      } catch (_) {}
    }
    try {
      return DynamicLibrary.process();
    } catch (_) {}
    throw const CodexProviderSyncException(
      'libsqlite3.dylib not found on macOS.',
    );
  }

  final candidates = [
    'winsqlite3.dll',
    'windows\\runner\\resources\\sqlite3.dll',
    r'C:\Users\Administrator\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\DLLs\sqlite3.dll',
    'sqlite3.dll',
  ];
  for (final candidate in candidates) {
    try {
      return DynamicLibrary.open(candidate);
    } catch (_) {}
  }
  throw const CodexProviderSyncException(
    'sqlite3.dll not found. Put sqlite3.dll next to follow_codex.exe.',
  );
}

class _ProviderRead {
  const _ProviderRead(this.provider, this.implicit);

  final String provider;
  final bool implicit;
}

class _FirstLineRecord {
  const _FirstLineRecord({
    required this.firstLine,
    required this.separator,
    required this.offset,
  });

  final String firstLine;
  final String separator;
  final int offset;
}

class _SessionChange {
  const _SessionChange({
    required this.path,
    required this.originalFirstLine,
    required this.originalSeparator,
    required this.originalOffset,
    required this.originalModified,
    required this.updatedFirstLine,
  });

  factory _SessionChange.fromManifest(Map<String, dynamic> json) {
    return _SessionChange(
      path: json['path'] as String,
      originalFirstLine: json['originalFirstLine'] as String,
      originalSeparator: json['originalSeparator'] as String? ?? '\n',
      originalOffset: 0,
      originalModified: DateTime.parse(json['originalModified'] as String),
      updatedFirstLine: '',
    );
  }

  final String path;
  final String originalFirstLine;
  final String originalSeparator;
  final int originalOffset;
  final DateTime originalModified;
  final String updatedFirstLine;

  Map<String, dynamic> toManifest() => {
        'path': path,
        'originalFirstLine': originalFirstLine,
        'originalSeparator': originalSeparator,
        'originalModified': originalModified.toIso8601String(),
      };
}

class _CollectedSessions {
  const _CollectedSessions({
    required this.changes,
    required this.providerCounts,
    required this.encryptedCounts,
  });

  final List<_SessionChange> changes;
  final Map<String, Map<String, int>> providerCounts;
  final Map<String, Map<String, int>> encryptedCounts;
}

String _normalizeCodexHome(String? explicit) {
  if (explicit != null && explicit.trim().isNotEmpty) {
    return Directory(explicit).absolute.path;
  }
  final env = Platform.environment;
  final codexHome = env['CODEX_HOME'];
  if (codexHome != null && codexHome.trim().isNotEmpty) {
    return Directory(codexHome).absolute.path;
  }
  final home =
      (Platform.isWindows ? env['USERPROFILE'] : env['HOME']) ?? env['HOME'];
  if (home == null || home.trim().isEmpty) {
    throw const CodexProviderSyncException('Codex home cannot be resolved.');
  }
  return Directory('$home${Platform.pathSeparator}.codex').absolute.path;
}

_ProviderRead _readCurrentProvider(String configText) {
  for (final line in configText.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }
    if (trimmed.startsWith('[')) {
      break;
    }
    final match =
        RegExp(r'^model_provider\s*=\s*"([^"]+)"\s*$').firstMatch(trimmed);
    if (match != null) {
      return _ProviderRead(match.group(1)!, false);
    }
  }
  return const _ProviderRead(_defaultProvider, true);
}

List<String> _listConfiguredProviderIds(String configText) {
  final ids = <String>{_defaultProvider};
  final regex =
      RegExp(r'^\[model_providers\.([A-Za-z0-9_.-]+)]\s*$', multiLine: true);
  for (final match in regex.allMatches(configText)) {
    ids.add(match.group(1)!);
  }
  return ids.toList()..sort();
}

String _setRootProvider(String configText, String provider) {
  final lines = configText.split(RegExp(r'\r?\n'));
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim().startsWith('model_provider')) {
      lines[i] = 'model_provider = "$provider"';
      return lines.join('\n');
    }
    if (lines[i].trim().startsWith('[')) {
      lines.insert(i, 'model_provider = "$provider"');
      return lines.join('\n');
    }
  }
  lines.add('model_provider = "$provider"');
  return lines.join('\n');
}

Future<_FirstLineRecord> _readFirstLineRecord(File file) async {
  final reader = await file.open();
  final bytes = <int>[];
  var offset = 0;
  try {
    while (true) {
      final chunk = await reader.read(4096);
      if (chunk.isEmpty) {
        return _FirstLineRecord(
          firstLine: utf8.decode(bytes),
          separator: '',
          offset: offset,
        );
      }
      final newline = chunk.indexOf(10);
      if (newline == -1) {
        bytes.addAll(chunk);
        offset += chunk.length;
        continue;
      }
      bytes.addAll(chunk.sublist(0, newline));
      offset += newline + 1;
      final crlf = bytes.isNotEmpty && bytes.last == 13;
      if (crlf) {
        bytes.removeLast();
      }
      return _FirstLineRecord(
        firstLine: utf8.decode(bytes),
        separator: crlf ? '\r\n' : '\n',
        offset: offset,
      );
    }
  } finally {
    await reader.close();
  }
}

Future<bool> _filePrefixContainsBytes(
  File file, {
  required int startOffset,
  required List<int> marker,
  required int maxBytes,
}) async {
  if (marker.isEmpty || maxBytes <= 0) {
    return false;
  }
  final reader = await file.open();
  var remaining = maxBytes;
  var tail = <int>[];
  try {
    await reader.setPosition(startOffset);
    while (remaining > 0) {
      final chunkSize = remaining < 4096 ? remaining : 4096;
      final chunk = await reader.read(chunkSize);
      if (chunk.isEmpty) {
        return false;
      }
      remaining -= chunk.length;
      final searchable = [...tail, ...chunk];
      if (_containsBytes(searchable, marker)) {
        return true;
      }
      final keep = marker.length - 1;
      tail = searchable.length <= keep
          ? searchable
          : searchable.sublist(searchable.length - keep);
    }
    return false;
  } finally {
    await reader.close();
  }
}

bool _containsBytes(List<int> haystack, List<int> needle) {
  if (needle.length > haystack.length) {
    return false;
  }
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var matched = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matched = false;
        break;
      }
    }
    if (matched) {
      return true;
    }
  }
  return false;
}

Map<String, dynamic>? _parseSessionMeta(String firstLine) {
  try {
    final parsed = jsonDecode(firstLine);
    if (parsed is Map<String, dynamic> &&
        parsed['type'] == 'session_meta' &&
        parsed['payload'] is Map<String, dynamic>) {
      return parsed;
    }
  } catch (_) {}
  return null;
}

Map<String, Map<String, int>> _emptyCounts() {
  return {
    'sessions': <String, int>{},
    'archived_sessions': <String, int>{},
  };
}

void _increment(Map<String, int> counts, String provider) {
  counts[provider] = (counts[provider] ?? 0) + 1;
}

Map<String, Map<String, int>> _summarizeCounts(
  Map<String, Map<String, int>> counts,
) {
  return counts.map((scope, values) {
    final entries = values.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return MapEntry(scope, Map.fromEntries(entries));
  });
}

String _formatCounts(Map<String, int>? counts) {
  if (counts == null || counts.isEmpty) {
    return '(none)';
  }
  return counts.entries
      .map((entry) => '${entry.key}: ${entry.value}')
      .join(', ');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kb = bytes / 1024;
  if (kb < 1024) {
    return '${kb.toStringAsFixed(kb >= 10 ? 1 : 2)} KB';
  }
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(mb >= 10 ? 1 : 2)} MB';
}

Future<bool> _copyIfPresent(String source, String target) async {
  final sourceFile = File(source);
  if (!await sourceFile.exists()) {
    return false;
  }
  await File(target).parent.create(recursive: true);
  await sourceFile.copy(target);
  return true;
}

Future<int> _directorySize(Directory directory) async {
  if (!await directory.exists()) {
    return 0;
  }
  var total = 0;
  await for (final entity in directory.list(recursive: true)) {
    if (entity is File) {
      total += await entity.length();
    }
  }
  return total;
}

CodexProviderSyncException _wrap(Object error) {
  return error is CodexProviderSyncException
      ? error
      : CodexProviderSyncException(error.toString());
}
