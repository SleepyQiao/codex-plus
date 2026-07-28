import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/toolbar_metrics.dart';
import 'package:follow_codex/window_anchor.dart';

void main() {
  test('toolbar is placed outside the right edge and 100px below top', () {
    final anchor = CodexWindowAnchor();
    const bounds = WindowBounds(left: 100, top: 50, right: 900, bottom: 450);

    final placement = anchor.placementForBounds(
      bounds,
      toolbarHeight: ToolbarMetrics.heightForItemCount(4),
    );

    expect(placement.left, 905);
    expect(placement.top, 150);
  });

  test('toolbar window title is not treated as Codex target', () {
    final anchor = CodexWindowAnchor();

    expect(anchor.looksLikeCodexWindowTitle('FollowCodex'), isFalse);
  });

  test('browser tab titles are not treated as Codex app windows', () {
    final anchor = CodexWindowAnchor();

    expect(
      anchor.looksLikeCodexWindowTitle('Codex 配置 DeepSeek - Google Chrome'),
      isFalse,
    );
  });

  test('ChatGPT window from the Codex app package is treated as Codex target',
      () {
    final anchor = CodexWindowAnchor();

    expect(
      anchor.looksLikeCodexWindowIdentity(
        title: 'ChatGPT',
        processName: 'ChatGPT.exe',
        processPath:
            r'C:\Program Files\WindowsApps\OpenAI.Codex_26.707.3748.0_x64__2p2nqsd0c76g0\app\ChatGPT.exe',
      ),
      isTrue,
    );
    expect(
      anchor.looksLikeCodexWindowIdentity(
        title: 'ChatGPT',
        processName: 'chrome.exe',
        processPath: r'C:\Program Files\Google\Chrome\Application\chrome.exe',
      ),
      isFalse,
    );
  });

  test('target bounds must be large enough to be the main Codex window', () {
    final anchor = CodexWindowAnchor();

    expect(
      anchor.hasMainWindowSize(
        const WindowBounds(left: 0, top: 0, right: 159, bottom: 27),
      ),
      isFalse,
    );
    expect(
      anchor.hasMainWindowSize(
        const WindowBounds(left: 0, top: 0, right: 800, bottom: 520),
      ),
      isTrue,
    );
    expect(
      anchor.hasMainWindowSize(
        const WindowBounds(
          left: -32000,
          top: -32000,
          right: -31200,
          bottom: -31400,
        ),
      ),
      isFalse,
    );
  });

  test('visible target requires a non-null handle', () async {
    final anchor = CodexWindowAnchor();

    expect(await anchor.isUsableTargetWindow(null), isFalse);
  });

  test('current process lookup can find hidden toolbar window', () {
    final source = File('lib/window_anchor.dart').readAsStringSync();

    expect(source, contains('Future<int?> findCurrentProcessWindow()'));
    expect(
      source,
      isNot(contains('if (hwnd == 0 || IsWindowVisible(hwnd) == 0)')),
    );
  });
}
