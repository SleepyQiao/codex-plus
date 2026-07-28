import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('windows runner forwards transparent hit tests from child Flutter view',
      () {
    final source = File('windows/runner/win32_window.cpp').readAsStringSync();

    expect(source, contains('ChildWndProc'));
    expect(source, contains('GWLP_WNDPROC'));
    expect(source, contains('HTTRANSPARENT'));
    expect(source, contains('IsInteractiveClientPoint'));
    expect(source, contains('kCompanyPanelHitTestRight'));
  });

  test('windows runner clips the native window to interactive regions', () {
    final source = File('windows/runner/win32_window.cpp').readAsStringSync();
    final header = File('windows/runner/win32_window.h').readAsStringSync();

    expect(source, contains('SetWindowRgn'));
    expect(source, contains('CombineRgn'));
    expect(source, contains('ApplyInteractiveWindowRegion'));
    expect(header, contains('ApplyInteractiveWindowRegion'));
  });

  test('windows runner includes the gateway log panel region', () {
    final source = File('windows/runner/win32_window.cpp').readAsStringSync();

    expect(source, contains('kGatewayLogPanelHitTestLeft'));
    expect(source, contains('kGatewayLogPanelHitTestTop'));
    expect(source, contains('kGatewayLogPanelHitTestRight'));
    expect(source, contains('kGatewayLogPanelHitTestBottom'));
  });

  test('windows runner scales window regions for DPI', () {
    final source = File('windows/runner/win32_window.cpp').readAsStringSync();

    expect(source, contains('GetWindowScaleFactor'));
    expect(source, contains('ScaleRegionValue'));
    expect(source, contains('MonitorFromWindow'));
  });

  test('windows runner does not show before Dart attaches to Codex', () {
    final mainSource = File('windows/runner/main.cpp').readAsStringSync();
    final flutterWindowSource =
        File('windows/runner/flutter_window.cpp').readAsStringSync();

    expect(mainSource, isNot(contains('::ShowWindow(window.GetHandle()')));
    expect(flutterWindowSource, isNot(contains('SetNextFrameCallback')));
    expect(flutterWindowSource, isNot(contains('this->Show()')));
  });
}
