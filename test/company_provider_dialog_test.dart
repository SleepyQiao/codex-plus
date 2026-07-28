import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_profile_config.dart';
import 'package:follow_codex/codex_theme.dart';
import 'package:follow_codex/company_provider_dialog.dart';

void main() {
  test('builds a normal PowerShell window command', () {
    const dialog = CompanyProviderDialog();
    final arguments = dialog.buildPowerShellArguments(
      scriptPath: r'C:\Temp\follow_codex_company_dialog.ps1',
    );

    expect(arguments, contains('-STA'));
    expect(arguments, contains('-File'));
    expect(arguments, isNot(contains('-WindowStyle')));
    expect(dialog.processStartMode, ProcessStartMode.normal);
  });

  test('script uses an independent polished compact form', () {
    const dialog = CompanyProviderDialog();
    final script = dialog.buildPowerShellScript(
      initialSettings: const CompanyProviderSettings(
        baseUrl: 'http://old.test',
        bearerToken: 'old-token',
      ),
      resultPath: r'C:\Temp\company-result.json',
      themeMode: CodexThemeMode.light,
    );

    expect(script, contains('StartPosition = "CenterScreen"'));
    expect(
      script,
      contains(r'$form.ClientSize = New-Object System.Drawing.Size(420, 222)'),
    );
    expect(script, contains('FormBorderStyle = "None"'));
    expect(
        script, contains(r'$titleBar = New-Object System.Windows.Forms.Panel'));
    expect(script, contains(r'$titleBar.Height = 46'));
    expect(script, contains(r'$chip.Width = 62'));
    expect(script, contains(r'$chip.Height = 22'));
    expect(
        script,
        contains(
            r"$chip.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#203a37')"));
    expect(script, contains(r'$title.Font = New-Object System.Drawing.Font('));
    expect(script, contains(r'$subtitle.Top = 27'));
    expect(script, contains(r'$title.Add_MouseDown($dragDown)'));
    expect(script, contains(r'$title.Add_MouseMove($dragMove)'));
    expect(script, contains(r'$subtitle.Add_MouseDown($dragDown)'));
    expect(script, contains(r'$chip.Add_MouseDown($dragDown)'));
    expect(script, contains(r'$cursor.X - $form.Location.X'));
    expect(script, contains(r'$cursor.Y - $form.Location.Y'));
    expect(
      script,
      isNot(contains(r'New-Object System.Drawing.Point($_.X, $_.Y)')),
    );
    expect(script,
        contains(r'$closeButton = New-Object System.Windows.Forms.Button'));
    expect(script, contains(r'$chip.Text = '));
    expect(script,
        contains(r'$baseUrlBox = New-Object System.Windows.Forms.TextBox'));
    expect(script,
        contains(r'$tokenBox = New-Object System.Windows.Forms.TextBox'));
    expect(script,
        isNot(contains(r'$accent = New-Object System.Windows.Forms.Panel')));
    expect(script, contains('base_url'));
    expect(script, contains('experimental_bearer_token'));
    expect(script, contains('ConvertTo-Json -Compress'));
    expect(script, contains('company-result.json'));
  });

  test('script can label a deepseek provider dialog', () {
    const dialog = CompanyProviderDialog();
    final script = dialog.buildPowerShellScript(
      initialSettings: const CompanyProviderSettings(
        baseUrl: 'https://api.deepseek.com',
        bearerToken: '',
      ),
      resultPath: r'C:\Temp\deepseek-result.json',
      themeMode: CodexThemeMode.dark,
      providerLabel: 'DEEPSEEK',
      title: 'DeepSeek provider',
      subtitle: 'Edit Codex DeepSeek endpoint',
    );

    expect(script, contains("\$form.Text = 'DeepSeek provider'"));
    expect(script, contains("\$chip.Text = 'DEEPSEEK'"));
    expect(script, contains('Edit Codex DeepSeek endpoint'));
    expect(script, contains('https://api.deepseek.com'));
  });

  test('script avoids tiny fuzzy text sizes', () {
    const dialog = CompanyProviderDialog();
    final script = dialog.buildPowerShellScript(
      initialSettings: CompanyProviderSettings.defaults,
      resultPath: r'C:\Temp\company-result.json',
      themeMode: CodexThemeMode.dark,
    );

    expect(script, isNot(contains("Font('Segoe UI', 7")));
    expect(script, isNot(contains("Font('Segoe UI Semibold', 7")));
    expect(script, contains("Font('Segoe UI Semibold', 10"));
    expect(script, contains("Font('Segoe UI', 9"));
  });

  test('script uses dark palette when requested', () {
    const dialog = CompanyProviderDialog();
    final script = dialog.buildPowerShellScript(
      initialSettings: CompanyProviderSettings.defaults,
      resultPath: r'C:\Temp\company-result.json',
      themeMode: CodexThemeMode.dark,
    );

    expect(script, contains("FromHtml('#0f1210')"));
    expect(script, contains("FromHtml('#171b18')"));
    expect(script, contains("FromHtml('#202421')"));
    expect(script, contains("FromHtml('#fff3d2')"));
    expect(script, contains("FromHtml('#d8d0c1')"));
    expect(script, contains("FromHtml('#e5bb5d')"));
    expect(script, isNot(contains("FromHtml('#4fd1c5')")));
  });

  test('parses accepted settings from result json', () {
    const dialog = CompanyProviderDialog();
    final settings = dialog.parseResult('''
{"base_url":"http://new.test","experimental_bearer_token":"new-token"}
''');

    expect(settings?.baseUrl, 'http://new.test');
    expect(settings?.bearerToken, 'new-token');
  });

  test('treats blank result as cancelled', () {
    const dialog = CompanyProviderDialog();

    expect(dialog.parseResult(''), isNull);
  });
}
