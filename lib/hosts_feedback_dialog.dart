import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'codex_theme.dart';

class HostsFeedbackDialog {
  const HostsFeedbackDialog();

  ProcessStartMode get processStartMode => ProcessStartMode.normal;

  Future<void> show({
    required String title,
    required String message,
    required bool isError,
    CodexThemeMode themeMode = CodexThemeMode.light,
    BuildContext? context,
  }) async {
    if (Platform.isMacOS) {
      await _showMacosDialog(title: title, message: message, isError: isError);
      return;
    }
    if (!Platform.isWindows) {
      return;
    }

    final scriptFile = await _writeScriptFile(
      title: title,
      message: message,
      isError: isError,
      themeMode: themeMode,
    );
    final process = await Process.start(
      'powershell.exe',
      buildPowerShellArguments(scriptPath: scriptFile.path),
      mode: processStartMode,
    );
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr
        .transform(utf8.decoder)
        .listen(stderr.write)
        .asFuture<void>());
    unawaited(process.exitCode);
  }

  Future<void> _showMacosDialog({
    required String title,
    required String message,
    required bool isError,
  }) async {
    final icon = isError ? 'stop' : 'note';
    final script = 'display dialog ${jsonEncode(message)} '
        'with title ${jsonEncode(title)} '
        'buttons {"OK"} default button "OK" with icon $icon';
    await Process.run('osascript', ['-e', script]);
  }

  List<String> buildPowerShellArguments({String? scriptPath}) {
    return [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-STA',
      '-File',
      scriptPath ?? _scriptPath,
    ];
  }

  String buildPowerShellScript({
    required String title,
    required String message,
    required bool isError,
    CodexThemeMode themeMode = CodexThemeMode.light,
  }) {
    final accent = isError ? '#c44a35' : '#e5bb5d';
    final dark = themeMode == CodexThemeMode.dark;
    final formBack = dark ? '#151816' : '#f3eadb';
    final surfaceBack = dark ? '#202421' : '#fffdf7';
    final titleColor = dark ? '#fff3d2' : '#203a37';
    final messageColor = dark ? '#d8d0c1' : '#5f574d';
    final buttonBack = dark ? '#e5bb5d' : '#203a37';
    final buttonBorder = dark ? '#e5bb5d' : '#182f2c';
    final buttonText = dark ? '#15140f' : '#fffdf7';
    return '''
\$logPath = Join-Path \$env:TEMP 'follow_codex_hosts_dialog.log'
try {
"START \$(Get-Date -Format o)" | Out-File -FilePath \$logPath -Encoding utf8 -Append
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

\$form = New-Object System.Windows.Forms.Form
\$form.Text = 'FollowCodex'
\$dialogWidth = 420
\$minDialogHeight = 156
\$buttonGap = 16
\$bottomPadding = 18
\$form.ClientSize = New-Object System.Drawing.Size(\$dialogWidth, \$minDialogHeight)
\$form.StartPosition = "CenterScreen"
\$form.FormBorderStyle = "None"
\$form.TopMost = \$true
\$form.ShowInTaskbar = \$true
\$form.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$formBack')
\$contentLeft = 18
\$contentRight = 18
\$contentTop = 16
\$textLeft = \$contentLeft + 18
\$contentWidth = \$dialogWidth - \$textLeft - \$contentRight

\$surface = New-Object System.Windows.Forms.Panel
\$surface.Left = 0
\$surface.Top = 0
\$surface.Width = \$form.ClientSize.Width
\$surface.Height = \$form.ClientSize.Height
\$surface.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$surfaceBack')
\$surface.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
\$surface.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right

\$statusMark = New-Object System.Windows.Forms.Panel
\$statusMark.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$accent')
\$statusMark.Left = \$contentLeft
\$statusMark.Width = 8
\$statusMark.Height = 8

\$title = New-Object System.Windows.Forms.Label
\$title.Text = @'
${_escapeHereString(title)}
'@
\$title.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$titleColor')
\$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10, [System.Drawing.FontStyle]::Regular)
\$title.Left = \$textLeft
\$title.Top = \$contentTop
\$title.Width = \$contentWidth
\$title.Height = 22
\$statusMark.Top = \$title.Top + 5

\$message = New-Object System.Windows.Forms.Label
\$message.Text = @'
${_escapeHereString(message)}
'@
\$message.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$messageColor')
\$message.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Regular)
\$message.Left = \$textLeft
\$message.Top = \$title.Top + \$title.Height + 6
\$message.Width = \$contentWidth
\$message.AutoSize = \$false
\$message.MaximumSize = New-Object System.Drawing.Size(\$contentWidth, 0)

\$button = New-Object System.Windows.Forms.Button
\$button.Text = "OK"
\$button.Width = 52
\$button.Height = 24
\$messageSize = [System.Windows.Forms.TextRenderer]::MeasureText(\$message.Text, \$message.Font, (New-Object System.Drawing.Size(\$contentWidth, 0)), [System.Windows.Forms.TextFormatFlags]::WordBreak)
\$message.Height = \$messageSize.Height
\$dialogHeight = [Math]::Max(\$minDialogHeight, \$message.Top + \$message.Height + \$buttonGap + \$button.Height + \$bottomPadding)
\$form.ClientSize = New-Object System.Drawing.Size(\$dialogWidth, \$dialogHeight)
\$surface.Width = \$form.ClientSize.Width
\$surface.Height = \$form.ClientSize.Height
\$button.Left = \$form.ClientSize.Width - \$button.Width - \$contentRight
\$button.Top = \$form.ClientSize.Height - \$button.Height - \$bottomPadding
\$button.Anchor = [System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom
\$button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
\$button.FlatAppearance.BorderSize = 1
\$button.FlatAppearance.BorderColor = [System.Drawing.ColorTranslator]::FromHtml('$buttonBorder')
\$button.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$buttonBack')
\$button.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$buttonText')
\$button.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8, [System.Drawing.FontStyle]::Regular)
\$button.Add_Click({ \$form.Close() })

\$form.AcceptButton = \$button
\$form.CancelButton = \$button
\$surface.Controls.Add(\$statusMark)
\$surface.Controls.Add(\$title)
\$surface.Controls.Add(\$message)
\$surface.Controls.Add(\$button)
\$form.Controls.Add(\$surface)
\$form.Add_Shown({
  \$form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
  \$form.Activate()
  \$form.BringToFront()
})
[System.Windows.Forms.Application]::Run(\$form)
} catch {
  "ERROR \$(Get-Date -Format o)" | Out-File -FilePath \$logPath -Encoding utf8 -Append
  \$_ | Out-String | Out-File -FilePath \$logPath -Encoding utf8 -Append
}
''';
  }

  String _escapeHereString(String value) {
    return value.replaceAll("'@", "'`@");
  }

  List<int> buildPowerShellScriptBytes({
    required String title,
    required String message,
    required bool isError,
    CodexThemeMode themeMode = CodexThemeMode.light,
  }) {
    return <int>[
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(
        buildPowerShellScript(
          title: title,
          message: message,
          isError: isError,
          themeMode: themeMode,
        ),
      ),
    ];
  }

  Future<File> _writeScriptFile({
    required String title,
    required String message,
    required bool isError,
    required CodexThemeMode themeMode,
  }) async {
    final file = File(_scriptPath);
    await file.writeAsBytes(
      buildPowerShellScriptBytes(
        title: title,
        message: message,
        isError: isError,
        themeMode: themeMode,
      ),
      flush: true,
    );
    return file;
  }

  String get _scriptPath =>
      '${Directory.systemTemp.path}\\follow_codex_hosts_dialog.ps1';
}
