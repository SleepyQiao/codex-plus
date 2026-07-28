import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('windows installer opens the install directory after install', () {
    final script = File('tool/package_windows_installer.ps1').readAsStringSync();

    expect(script, contains("Start-Process -FilePath 'explorer.exe'"));
    expect(script, contains(r'-ArgumentList $installDir'));
  });
}
