import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/svg_asset_icon.dart';

void main() {
  test('parses official svg icon paths from assets', () {
    for (final path in [
      'assets/icons/deepseek.svg',
      'assets/icons/chatglm.svg',
      'assets/icons/qwen.svg',
      'assets/icons/sync.svg',
    ]) {
      final svg = File(path).readAsStringSync();
      final data =
          RegExp(r'<path[^>]*\sd="([^"]+)"').firstMatch(svg)!.group(1)!;

      expect(SvgPathParser.parse(data).getBounds().isEmpty, isFalse);
    }
  });

  test('parses polygon points used by zhipu svg icons', () {
    final path = SvgPathParser.parsePolygonPoints(
      '24.3,7.1 13.14,22.91 5.7,22.91 16.86,7.1',
    );

    expect(path.getBounds().isEmpty, isFalse);
    expect(path.getBounds().left, closeTo(5.7, 0.001));
    expect(path.getBounds().right, closeTo(24.3, 0.001));
  });

  test('renders sync as the fluent filled iconify asset', () {
    final svg = File('assets/icons/sync.svg').readAsStringSync();

    expect(svg, contains('viewBox="0 0 24 24"'));
    expect(svg, contains('M15.891 3.047'));
    expect(SvgAssetIcon.isStrokeSvg(svg), isFalse);
  });
}
