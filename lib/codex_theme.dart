import 'dart:async';
import 'dart:io';

enum CodexThemeMode {
  light,
  dark,
}

extension CodexThemeModeValue on CodexThemeMode {
  String get configValue => switch (this) {
        CodexThemeMode.light => 'light',
        CodexThemeMode.dark => 'dark',
      };
}

class CodexThemeReader {
  CodexThemeReader({String? configPath})
      : configPath = configPath ?? _defaultConfigPath;

  static final String _defaultConfigPath = resolveDefaultConfigPath(
    Platform.environment,
  );

  static const legacyConfigPath = r'C:\Users\Administrator\.codex\config.toml';

  final String configPath;

  static String resolveDefaultConfigPath(Map<String, String> environment) {
    final codexHome = environment['CODEX_HOME'];
    if (codexHome != null && codexHome.trim().isNotEmpty) {
      return _joinPath(codexHome, 'config.toml');
    }

    final userProfile = environment['USERPROFILE'];
    if (userProfile != null && userProfile.trim().isNotEmpty) {
      return _joinPath(
        _joinPath(userProfile, '.codex'),
        'config.toml',
      );
    }

    final home = environment['HOME'];
    if (home != null && home.trim().isNotEmpty) {
      return _joinPath(_joinPath(home, '.codex'), 'config.toml');
    }

    return legacyConfigPath;
  }

  static String _joinPath(String parent, String child) {
    final normalized = parent.endsWith(r'\') || parent.endsWith('/')
        ? parent.substring(0, parent.length - 1)
        : parent;
    final separator = _pathSeparatorFor(normalized);
    return '$normalized$separator$child';
  }

  static String _pathSeparatorFor(String path) {
    if (path.contains(r'\') || RegExp(r'^[A-Za-z]:').hasMatch(path)) {
      return r'\';
    }
    return Platform.pathSeparator;
  }

  Future<CodexThemeMode> read() async {
    final file = File(configPath);
    try {
      if (!await file.exists()) {
        return CodexThemeMode.light;
      }

      return parse(await file.readAsString());
    } on FileSystemException {
      return CodexThemeMode.light;
    }
  }

  Future<void> write(CodexThemeMode mode) async {
    final file = File(configPath);
    String content = '';
    if (await file.exists()) {
      content = await file.readAsString();
    } else {
      await file.parent.create(recursive: true);
    }

    final updated = setAppearanceTheme(content, mode);
    if (updated == content) {
      return;
    }

    await file.writeAsString(updated, flush: true);
  }

  Stream<CodexThemeMode> watch({
    Duration debounce = const Duration(milliseconds: 160),
  }) async* {
    yield await read();

    final file = File(configPath);
    final parent = file.parent;
    if (!await parent.exists()) {
      return;
    }

    CodexThemeMode lastTheme = await read();
    Timer? timer;
    Timer? pollTimer;
    var reading = false;
    final controller = StreamController<CodexThemeMode>();
    Future<void> emitIfChanged() async {
      if (reading) {
        return;
      }
      reading = true;
      try {
        final nextTheme = await _readStable(file);
        if (nextTheme == lastTheme) {
          return;
        }

        lastTheme = nextTheme;
        controller.add(nextTheme);
      } finally {
        reading = false;
      }
    }

    final subscription = parent.watch().listen((event) {
      if (!_isConfigEvent(event, file)) {
        return;
      }

      timer?.cancel();
      timer = Timer(debounce, emitIfChanged);
    });
    pollTimer = Timer.periodic(
      debounce == Duration.zero ? const Duration(milliseconds: 20) : debounce,
      (_) => unawaited(emitIfChanged()),
    );

    try {
      yield* controller.stream;
    } finally {
      timer?.cancel();
      pollTimer.cancel();
      await subscription.cancel();
      await controller.close();
    }
  }

  Future<CodexThemeMode> _readStable(File file) async {
    for (var attempt = 0; attempt < 3; attempt += 1) {
      try {
        if (!await file.exists()) {
          return CodexThemeMode.light;
        }
        final content = await file.readAsString();
        if (content.trim().isNotEmpty || attempt == 2) {
          return parse(content);
        }
      } on FileSystemException {
        if (attempt == 2) {
          return CodexThemeMode.light;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
    return CodexThemeMode.light;
  }

  static CodexThemeMode parse(String content) {
    var inDesktopSection = false;

    for (final rawLine in content.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) {
        continue;
      }

      final sectionMatch = RegExp(r'^\[([^\]]+)\]$').firstMatch(line);
      if (sectionMatch != null) {
        inDesktopSection = sectionMatch.group(1) == 'desktop';
        continue;
      }

      if (!inDesktopSection) {
        continue;
      }

      final themeMatch =
          RegExp(r'^appearanceTheme\s*=\s*"([^"]*)"\s*$').firstMatch(line);
      final theme = parseAppearanceValue(themeMatch?.group(1));
      if (theme != null) return theme;
    }

    return CodexThemeMode.light;
  }

  static CodexThemeMode? parseAppearanceValue(Object? value) {
    final theme = value?.toString().trim().toLowerCase();
    if (theme == 'dark') {
      return CodexThemeMode.dark;
    }
    if (theme == 'light') {
      return CodexThemeMode.light;
    }
    return null;
  }

  static String setAppearanceTheme(String content, CodexThemeMode mode) {
    final value = mode.configValue;
    final newline = content.contains('\r\n') ? '\r\n' : '\n';
    final lines = content.split(RegExp(r'\r?\n'));
    var inDesktopSection = false;
    var desktopHeaderIndex = -1;
    var desktopInsertIndex = -1;

    for (var index = 0; index < lines.length; index += 1) {
      final line = lines[index].trim();
      final sectionMatch = RegExp(r'^\[([^\]]+)\]$').firstMatch(line);
      if (sectionMatch != null) {
        if (inDesktopSection && desktopInsertIndex == -1) {
          desktopInsertIndex = index;
        }
        inDesktopSection = sectionMatch.group(1) == 'desktop';
        if (inDesktopSection) {
          desktopHeaderIndex = index;
        }
        continue;
      }

      if (!inDesktopSection) {
        continue;
      }

      if (RegExp(r'^appearanceTheme\s*=').hasMatch(line)) {
        lines[index] = 'appearanceTheme = "$value"';
        return lines.join(newline);
      }
    }

    if (desktopHeaderIndex != -1) {
      final insertAt =
          desktopInsertIndex == -1 ? lines.length : desktopInsertIndex;
      lines.insert(insertAt, 'appearanceTheme = "$value"');
      return lines.join(newline);
    }

    if (content.trim().isEmpty) {
      return '[desktop]$newline'
          'appearanceTheme = "$value"$newline';
    }

    final suffix =
        content.endsWith('\n') || content.endsWith('\r\n') ? '' : newline;
    return '$content$suffix$newline[desktop]$newline'
        'appearanceTheme = "$value"$newline';
  }

  bool _isConfigEvent(FileSystemEvent event, File configFile) {
    return event.path.toLowerCase() == configFile.path.toLowerCase();
  }
}
