import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

enum CodexTurnSignal { started, completed }

enum PetAnimationMode {
  catChasesMouse('cat_chases_mouse', '猫追老鼠', true),
  catFishing('cat_fishing', '小猫钓鱼', true),
  catPeeking('cat_peeking', '小猫偷窥', true);

  const PetAnimationMode(this.storageValue, this.label, this.isAvailable);

  final String storageValue;
  final String label;
  final bool isAvailable;

  static PetAnimationMode fromStorageValue(String value) {
    return PetAnimationMode.values.firstWhere(
      (mode) => mode.storageValue == value,
      orElse: () => PetAnimationMode.catChasesMouse,
    );
  }
}

class CodexTurnMonitor {
  CodexTurnMonitor(this._readLogs);

  final Future<String> Function() _readLogs;
  String? _lastEvent;

  Future<CodexTurnSignal?> poll() async {
    final lines = (await _readLogs()).split('\n');
    String? latest;
    CodexTurnSignal? signal;
    for (final line in lines) {
      if (line.contains('method=turn/start') ||
          line.contains('"type":"task_started"')) {
        latest = line;
        signal = CodexTurnSignal.started;
      } else if (line.contains('kind=turn-complete') ||
          line.contains('"type":"task_complete"') ||
          line.contains('"type":"turn_aborted"') ||
          line.contains('latestTurnStatus=completed') ||
          line.contains('latestTurnStatus=failed') ||
          line.contains('latestTurnStatus=interrupted')) {
        latest = line;
        signal = CodexTurnSignal.completed;
      }
    }
    if (latest == null || signal == null || latest == _lastEvent) {
      return null;
    }
    _lastEvent = latest;
    return signal;
  }

  void reset() => _lastEvent = null;
}

/// Reads task lifecycle records emitted by the local Codex desktop runtime.
class CodexSessionEventReader {
  CodexSessionEventReader({this.rootPath});

  final String? rootPath;
  final Map<String, int> _readOffsets = <String, int>{};

  String get _rootPath {
    if (rootPath != null) return rootPath!;
    final home = Platform.environment['HOME'] ?? Directory.current.path;
    return '$home${Platform.pathSeparator}.codex${Platform.pathSeparator}sessions';
  }

  Future<String> readLatest() async {
    final directory = Directory(_rootPath);
    if (!await directory.exists()) return '';

    final files = <_SessionFile>[];
    await for (final entity
        in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.jsonl')) continue;
      try {
        files.add(_SessionFile(entity, await entity.lastModified()));
      } catch (_) {
        // A session can be rotated while the toolbar is scanning it.
      }
    }
    files.sort((a, b) => a.modified.compareTo(b.modified));
    if (files.isEmpty) return '';

    final latest = files.last;
    try {
      return _taskEvents(await _readNewContent(latest.file)).join('\n');
    } catch (_) {
      // Ignore a partial line while Codex is appending a session event.
      return '';
    }
  }

  Future<String> _readNewContent(File file) async {
    final length = await file.length();
    final previousOffset = _readOffsets[file.path] ?? 0;
    final start = previousOffset > length ? 0 : previousOffset;
    final handle = await file.open();
    try {
      await handle.setPosition(start);
      final bytes = await handle.read(length - start);
      _readOffsets[file.path] = length;
      return utf8.decode(bytes, allowMalformed: true);
    } finally {
      await handle.close();
    }
  }

  Iterable<String> _taskEvents(String text) sync* {
    for (final line in const LineSplitter().convert(text)) {
      if (!line.contains('"type":"task_') &&
          !line.contains('"type":"turn_aborted"')) {
        continue;
      }
      try {
        final event = jsonDecode(line);
        if (event is! Map || event['type'] != 'event_msg') continue;
        final payload = event['payload'];
        if (payload is! Map) continue;
        final type = payload['type'];
        if (type == 'task_started' ||
            type == 'task_complete' ||
            type == 'turn_aborted') {
          yield line;
        }
      } on FormatException {
        // The final line can be incomplete while the runtime is writing it.
      }
    }
  }
}

class _SessionFile {
  const _SessionFile(this.file, this.modified);

  final File file;
  final DateTime modified;
}

class PetAnimationSettingsStore {
  PetAnimationSettingsStore({
    String? path,
    Map<String, String>? environment,
  }) : path = path ?? _defaultPath(environment ?? Platform.environment);

  final String path;

  Future<bool> readEnabled() async {
    final file = File(path);
    if (!await file.exists()) {
      return false;
    }
    return (await file.readAsString()).trim().toLowerCase() == 'true';
  }

  Future<void> writeEnabled(bool enabled) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString('$enabled\n', flush: true);
  }

  static String _defaultPath(Map<String, String> environment) {
    final home = environment['HOME'];
    if (home != null && home.trim().isNotEmpty) {
      return '${home.trim()}/Library/Application Support/FollowCodex/pet-enabled.txt';
    }
    final appData = environment['APPDATA'];
    if (appData != null && appData.trim().isNotEmpty) {
      return '${appData.trim()}${Platform.pathSeparator}FollowCodex${Platform.pathSeparator}pet-enabled.txt';
    }
    return '${Directory.systemTemp.path}${Platform.pathSeparator}FollowCodex${Platform.pathSeparator}pet-enabled.txt';
  }
}

class PetAnimationModeStore {
  PetAnimationModeStore({
    String? path,
    Map<String, String>? environment,
  }) : path = path ?? _defaultPath(environment ?? Platform.environment);

  final String path;

  Future<PetAnimationMode> read() async {
    final file = File(path);
    if (!await file.exists()) {
      return PetAnimationMode.catChasesMouse;
    }
    return PetAnimationMode.fromStorageValue(
        (await file.readAsString()).trim());
  }

  Future<void> write(PetAnimationMode mode) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString('${mode.storageValue}\n', flush: true);
  }

  static String _defaultPath(Map<String, String> environment) {
    final home = environment['HOME'];
    if (home != null && home.trim().isNotEmpty) {
      return '${home.trim()}/Library/Application Support/FollowCodex/pet-animation-mode.txt';
    }
    final appData = environment['APPDATA'];
    if (appData != null && appData.trim().isNotEmpty) {
      return '${appData.trim()}${Platform.pathSeparator}FollowCodex${Platform.pathSeparator}pet-animation-mode.txt';
    }
    return '${Directory.systemTemp.path}${Platform.pathSeparator}FollowCodex${Platform.pathSeparator}pet-animation-mode.txt';
  }
}

class PetOverlayController {
  const PetOverlayController();

  static const _channel = MethodChannel('follow_codex/pet_overlay');

  Future<void> startHunt() => _channel.invokeMethod<void>('startHunt');
  Future<void> startFishing(Map<String, double> target) =>
      _channel.invokeMethod<void>('startFishing', target);
  Future<void> updateFishing(Map<String, double> target) =>
      _channel.invokeMethod<void>('updateFishing', target);
  Future<void> startPeeking(Map<String, double> target) =>
      _channel.invokeMethod<void>('startPeeking', target);
  Future<void> updatePeeking(Map<String, double> target) =>
      _channel.invokeMethod<void>('updatePeeking', target);
  Future<void> finishHunt() => _channel.invokeMethod<void>('finishHunt');
  Future<void> hide() => _channel.invokeMethod<void>('hide');
}
