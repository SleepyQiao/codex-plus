import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_theme.dart';

void main() {
  test('default config path prefers CODEX_HOME', () {
    final path = CodexThemeReader.resolveDefaultConfigPath({
      'CODEX_HOME': r'D:\CodexHome',
      'USERPROFILE': r'C:\Users\Other',
    });

    expect(path, r'D:\CodexHome\config.toml');
  });

  test('default config path falls back to USERPROFILE codex home', () {
    final path = CodexThemeReader.resolveDefaultConfigPath({
      'USERPROFILE': r'C:\Users\Other',
    });

    expect(path, r'C:\Users\Other\.codex\config.toml');
  });

  test('default config path keeps legacy fallback when env is unavailable', () {
    expect(
      CodexThemeReader.resolveDefaultConfigPath({}),
      r'C:\Users\Administrator\.codex\config.toml',
    );
  });

  test('parses dark appearance theme from desktop section', () {
    const content = '''
model = "gpt-5.5"

[desktop]
appearanceTheme = "dark"
localeOverride = "zh-CN"
''';

    expect(CodexThemeReader.parse(content), CodexThemeMode.dark);
  });

  test('parses light appearance theme from desktop section', () {
    const content = '''
[desktop]
appearanceTheme = "light"
''';

    expect(CodexThemeReader.parse(content), CodexThemeMode.light);
  });

  test('defaults to light when appearance theme is missing or unknown', () {
    expect(CodexThemeReader.parse('[desktop]\n'), CodexThemeMode.light);
    expect(
      CodexThemeReader.parse('[desktop]\nappearanceTheme = "system"\n'),
      CodexThemeMode.light,
    );
  });

  test('ignores appearance theme outside desktop section', () {
    const content = '''
appearanceTheme = "dark"

[other]
appearanceTheme = "dark"
''';

    expect(CodexThemeReader.parse(content), CodexThemeMode.light);
  });

  test('watch emits updated theme when config file changes', () async {
    final tempDir = await Directory.systemTemp.createTemp('codex_theme_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final configFile = File('${tempDir.path}/config.toml');
    await configFile.writeAsString('[desktop]\nappearanceTheme = "light"\n');

    final reader = CodexThemeReader(configPath: configFile.path);
    final events = <CodexThemeMode>[];
    final subscription = reader.watch(debounce: Duration.zero).listen(
          events.add,
        );
    addTearDown(subscription.cancel);

    await expectLater(
      Stream<void>.periodic(const Duration(milliseconds: 20)).take(20),
      emitsThrough(anything),
    );
    await configFile.writeAsString('[desktop]\nappearanceTheme = "dark"\n');

    await expectLater(
      Stream<void>.periodic(const Duration(milliseconds: 30)).take(40),
      emitsThrough(anything),
    );

    expect(events, containsAllInOrder([
      CodexThemeMode.light,
      CodexThemeMode.dark,
    ]));
  });
}
