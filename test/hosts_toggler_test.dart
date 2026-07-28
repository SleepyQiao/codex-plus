import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/hosts_toggler.dart';

void main() {
  test('toggle writes and verifies a configured hosts file', () async {
    final tempDir = await Directory.systemTemp.createTemp('hosts_toggler_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final hostsFile = File('${tempDir.path}/hosts');
    await hostsFile.writeAsString('127.0.0.1 localhost\r\n');

    final result = await HostsToggler(hostsPath: hostsFile.path).toggle();

    expect(result.enabled, isTrue);
    expect(result.verified, isTrue);
    expect(await hostsFile.readAsString(), contains(HostsToggler.entryLine));
  });

  test('detects managed hosts block', () {
    const content = '''
# FollowCodex hosts toggle begin
127.0.0.1 chatgpt.com api.openai.com openai.com
# FollowCodex hosts toggle end
''';

    expect(HostsToggler().isEnabled(content), isTrue);
  });

  test('detects manually configured target host', () {
    const content = '127.0.0.1 chatgpt.com # manual';

    expect(HostsToggler().isEnabled(content), isTrue);
  });

  test('addContent writes a single target line and removes duplicates', () {
    const content = '''
127.0.0.1 localhost
0.0.0.0 chatgpt.com example.com
127.0.0.1 api.openai.com
127.0.0.1 openai.com
''';

    final updated = HostsToggler().addContent(content);
    final tokens = updated.split(RegExp(r'\s+'));

    expect(updated, contains(HostsToggler.entryLine));
    expect(tokens.where((token) => token == 'chatgpt.com'), hasLength(1));
    expect(tokens.where((token) => token == 'api.openai.com'), hasLength(1));
    expect(tokens.where((token) => token == 'openai.com'), hasLength(1));
    expect(updated, contains('0.0.0.0 example.com'));
  });

  test('addContent appends only the hosts line after existing text', () {
    const content = '127.0.0.1 localhost';

    final updated = HostsToggler().addContent(content);

    expect(updated, '127.0.0.1 localhost\r\n${HostsToggler.entryLine}\r\n');
    expect(updated, isNot(contains(HostsToggler.beginMarker)));
    expect(updated, isNot(contains(HostsToggler.endMarker)));
  });

  test('addContent appends before trailing blank lines', () {
    const content = 'first\r\nsecond\r\n\r\n\r\n';

    final updated = HostsToggler().addContent(content);

    expect(updated, 'first\r\nsecond\r\n${HostsToggler.entryLine}\r\n');
  });

  test('removeContent removes target hosts and preserves unrelated hosts', () {
    const content = '''
127.0.0.1 localhost
127.0.0.1 chatgpt.com api.openai.com openai.com example.test # keep comment
# FollowCodex hosts toggle begin
127.0.0.1 chatgpt.com api.openai.com openai.com
# FollowCodex hosts toggle end
''';

    final updated = HostsToggler().removeContent(content);

    expect(updated, isNot(contains('chatgpt.com')));
    expect(updated, isNot(contains('api.openai.com')));
    expect(updated, isNot(contains('openai.com')));
    expect(updated, contains('127.0.0.1 example.test # keep comment'));
    expect(updated, contains('127.0.0.1 localhost'));
  });
}
