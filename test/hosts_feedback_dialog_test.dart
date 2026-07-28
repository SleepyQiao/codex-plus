import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_theme.dart';
import 'package:follow_codex/hosts_feedback_dialog.dart';

void main() {
  test('builds a centered dialog script file command', () {
    const dialog = HostsFeedbackDialog();
    final arguments = dialog.buildPowerShellArguments(
      scriptPath: r'C:\Temp\follow_codex_hosts_dialog.ps1',
    );

    expect(arguments, contains('-STA'));
    expect(arguments, contains('-File'));

    final fileIndex = arguments.indexOf('-File') + 1;
    final scriptPath = arguments[fileIndex];

    expect(scriptPath, endsWith('.ps1'));
  });

  test('does not start minimized so the dialog remains visible', () {
    const dialog = HostsFeedbackDialog();
    final arguments = dialog.buildPowerShellArguments(
      scriptPath: r'C:\Temp\follow_codex_hosts_dialog.ps1',
    );

    expect(arguments, isNot(contains('-WindowStyle')));
    expect(arguments, isNot(contains('Minimized')));
  });

  test('uses attached stdio so the WinForms dialog remains visible', () {
    const dialog = HostsFeedbackDialog();

    expect(dialog.processStartMode, ProcessStartMode.normal);
  });

  test('script writes diagnostics and centers the dialog', () {
    const dialog = HostsFeedbackDialog();
    final script = dialog.buildPowerShellScript(
      title: 'Hosts enabled',
      message: 'Hosts entry added.',
      isError: false,
    );

    expect(script, contains(r'$logPath'));
    expect(script, contains('StartPosition = "CenterScreen"'));
    expect(script, contains('FormBorderStyle = "None"'));
    expect(
      script,
      contains(
        r'$form.WindowState = [System.Windows.Forms.FormWindowState]::Normal',
      ),
    );
    expect(script, contains(r'$dialogWidth = 420'));
    expect(script, contains(r'$minDialogHeight = 156'));
    expect(
      script,
      contains(
        r'$form.ClientSize = New-Object System.Drawing.Size($dialogWidth, $minDialogHeight)',
      ),
    );
    expect(
        script,
        contains(
            r'$surface.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle'));
    expect(script,
        contains(r'$statusMark = New-Object System.Windows.Forms.Panel'));
    expect(
        script,
        contains(
            r'$statusMark.BackColor = [System.Drawing.ColorTranslator]::FromHtml'));
    expect(
      script,
      contains(
        r'$button.Left = $form.ClientSize.Width - $button.Width - $contentRight',
      ),
    );
    expect(
      script,
      contains(
        r'$button.Top = $form.ClientSize.Height - $button.Height - $bottomPadding',
      ),
    );
    expect(script, contains('[System.Windows.Forms.AnchorStyles]::Bottom'));
    expect(script, contains('Hosts enabled'));
    expect(script, contains('Hosts entry added.'));
  });

  test('script uses a refined toast grid for text and actions', () {
    const dialog = HostsFeedbackDialog();
    final script = dialog.buildPowerShellScript(
      title: 'Hosts enabled',
      message: 'Hosts entry added.',
      isError: false,
    );

    expect(script, contains(r'$contentLeft = 18'));
    expect(script, contains(r'$contentRight = 18'));
    expect(script, contains(r'$contentTop = 16'));
    expect(script, contains(r'$textLeft = $contentLeft + 18'));
    expect(script, contains(r'$title.Left = $textLeft'));
    expect(script, contains(r'$message.Left = $textLeft'));
    expect(script, contains(r'$message.AutoSize = $false'));
    expect(
        script,
        contains(
            r'$message.MaximumSize = New-Object System.Drawing.Size($contentWidth, 0)'));
    expect(
        script,
        contains(
            r'$messageSize = [System.Windows.Forms.TextRenderer]::MeasureText'));
    expect(script, contains(r'$message.Height = $messageSize.Height'));
    expect(
        script,
        contains(
            r'$form.ClientSize = New-Object System.Drawing.Size($dialogWidth, $dialogHeight)'));
    expect(script, contains(r'$statusMark.Left = $contentLeft'));
    expect(script, contains(r'$statusMark.Top = $title.Top + 5'));
    expect(script, contains(r'$statusMark.Width = 8'));
    expect(script, contains(r'$statusMark.Height = 8'));
    expect(script, contains(r'$button.Width = 52'));
    expect(script, contains(r'$button.Height = 24'));
    expect(
      script,
      contains(
        r'$button.Left = $form.ClientSize.Width - $button.Width - $contentRight',
      ),
    );
    expect(
      script,
      contains(
        r'$button.Top = $form.ClientSize.Height - $button.Height - $bottomPadding',
      ),
    );
  });

  test('encodes the PowerShell script with a UTF-8 BOM for Chinese text', () {
    const dialog = HostsFeedbackDialog();
    final bytes = dialog.buildPowerShellScriptBytes(
      title: 'Hosts failed',
      message: 'OS Error: 拒绝访问',
      isError: true,
    );

    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);

    final decoded = utf8.decode(bytes.skip(3).toList());
    expect(decoded, contains('拒绝访问'));
  });

  test('script uses dark palette when requested', () {
    const dialog = HostsFeedbackDialog();
    final script = dialog.buildPowerShellScript(
      title: 'Hosts enabled',
      message: 'Hosts entry added.',
      isError: false,
      themeMode: CodexThemeMode.dark,
    );

    expect(script, contains("FromHtml('#151816')"));
    expect(script, contains("FromHtml('#202421')"));
    expect(script, contains("FromHtml('#fff3d2')"));
    expect(script, contains("FromHtml('#d8d0c1')"));
    expect(script, contains("FromHtml('#e5bb5d')"));
    expect(script, contains("FromHtml('#15140f')"));
  });
}
