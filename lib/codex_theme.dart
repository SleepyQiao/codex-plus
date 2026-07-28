import 'dart:async';
import 'dart:io';

enum CodexThemeMode {
  light,
  dark,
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
    if (Platform.isWindows &&
        userProfile != null &&
        userProfile.trim().isNotEmpty) {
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
    return '$normalized${Platform.pathSeparator}$child';
  }

  Future<CodexThemeMode> read() async {
    final file = File(configPath);
    if (!await file.exists()) {
      return CodexThemeMode.light;
    }

    return parse(await file.readAsString());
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
    final controller = StreamController<CodexThemeMode>();
    Future<void> emitIfChanged() async {
      final nextTheme = await read();
      if (nextTheme == lastTheme) {
        return;
      }

      lastTheme = nextTheme;
      controller.add(nextTheme);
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
      final theme = themeMatch?.group(1)?.toLowerCase();
      if (theme == 'dark') {
        return CodexThemeMode.dark;
      }
      if (theme == 'light') {
        return CodexThemeMode.light;
      }
    }

    return CodexThemeMode.light;
  }

  bool _isConfigEvent(FileSystemEvent event, File configFile) {
    return event.path.toLowerCase() == configFile.path.toLowerCase();
  }
}
