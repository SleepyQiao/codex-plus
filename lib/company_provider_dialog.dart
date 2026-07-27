import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'codex_profile_config.dart';
import 'codex_theme.dart';

class CompanyProviderDialog {
  const CompanyProviderDialog();

  static const _macosChannel =
      MethodChannel('follow_codex/company_provider_dialog');

  ProcessStartMode get processStartMode => ProcessStartMode.normal;

  Future<CompanyProviderSettings?> show({
    required CompanyProviderSettings initialSettings,
    required CodexThemeMode themeMode,
    BuildContext? context,
    String providerLabel = 'OPENAI',
    String title = 'Company provider',
    String subtitle = 'Edit ChatGPT OpenAI endpoint',
  }) async {
    if (Platform.isMacOS) {
      return _showMacosDialog(
        initialSettings: initialSettings,
        providerLabel: providerLabel,
        title: title,
        subtitle: subtitle,
      );
    }
    if (!Platform.isWindows) {
      return null;
    }

    final resultPath = _resultPath;
    final resultFile = File(resultPath);
    if (await resultFile.exists()) {
      await resultFile.delete();
    }

    final scriptFile = await _writeScriptFile(
      initialSettings: initialSettings,
      resultPath: resultPath,
      themeMode: themeMode,
      providerLabel: providerLabel,
      title: title,
      subtitle: subtitle,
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
    await process.exitCode;

    if (!await resultFile.exists()) {
      return null;
    }
    return parseResult(await resultFile.readAsString());
  }

  // Kept as a fallback for an older Flutter runner that lacks the native panel.
  // ignore: unused_element
  Future<CompanyProviderSettings?> _showFlutterDialog({
    required BuildContext context,
    required CompanyProviderSettings initialSettings,
    required String providerLabel,
    required String title,
    required String subtitle,
  }) {
    final baseUrlController = TextEditingController(
      text: initialSettings.baseUrl,
    );
    final tokenController = TextEditingController(
      text: initialSettings.bearerToken,
    );

    return showDialog<CompanyProviderSettings>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var obscureToken = false;
        var submitting = false;
        final formKey = GlobalKey<FormState>();
        final scheme = Theme.of(dialogContext).colorScheme;
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final surface = isDark ? const Color(0xff202124) : Colors.white;
        final muted = isDark ? const Color(0xffa9adb5) : const Color(0xff687078);

        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: surface,
              surfaceTintColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 28),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: scheme.outline.withValues(alpha: isDark ? 0.55 : 0.22),
                ),
              ),
              titlePadding: const EdgeInsets.fromLTRB(24, 22, 16, 0),
              contentPadding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
              actionsPadding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              title: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      providerLabel,
                      style: TextStyle(
                        color: scheme.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: muted,
                            fontSize: 11.5,
                            height: 1.3,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: submitting
                        ? null
                        : () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
              content: SizedBox(
                width: 390,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: baseUrlController,
                        keyboardType: TextInputType.url,
                        enabled: !submitting,
                        decoration: const InputDecoration(
                          labelText: 'Base URL',
                          hintText: 'https://api.example.com',
                          prefixIcon: Icon(Icons.link, size: 18),
                        ),
                        validator: (value) {
                          final text = value?.trim() ?? '';
                          final uri = Uri.tryParse(text);
                          if (text.isEmpty) return '请输入 Base URL';
                          if (uri == null ||
                              !{'http', 'https'}.contains(uri.scheme) ||
                              uri.host.isEmpty) {
                            return '请输入有效的 http(s) 地址';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: tokenController,
                        enabled: !submitting,
                        obscureText: obscureToken,
                        decoration: InputDecoration(
                          labelText: 'Bearer Token',
                          prefixIcon: const Icon(Icons.key_outlined, size: 18),
                          suffixIcon: IconButton(
                            tooltip: obscureToken ? 'Show token' : 'Hide token',
                            onPressed: () {
                              setState(() {
                                obscureToken = !obscureToken;
                              });
                            },
                            icon: Icon(
                              obscureToken
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                        validator: (value) => value?.trim().isEmpty ?? true
                            ? '请输入 Bearer Token'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () {
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          setState(() {
                            submitting = true;
                          });
                          Navigator.of(dialogContext).pop(
                            CompanyProviderSettings(
                              baseUrl: baseUrlController.text.trim(),
                              bearerToken: tokenController.text.trim(),
                            ),
                          );
                        },
                  child: submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('应用'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(() {
      baseUrlController.dispose();
      tokenController.dispose();
    });
  }

  Future<CompanyProviderSettings?> _showMacosDialog({
    required CompanyProviderSettings initialSettings,
    required String providerLabel,
    required String title,
    required String subtitle,
  }) async {
    try {
      final value = await _macosChannel.invokeMethod<Object?>('show', {
        'title': title,
        'subtitle': subtitle,
        'providerLabel': providerLabel,
        'baseUrl': initialSettings.baseUrl,
        'bearerToken': initialSettings.bearerToken,
      });
      if (value is Map) {
        final baseUrl = value['base_url'];
        final token = value['experimental_bearer_token'];
        if (baseUrl is String && token is String) {
          return CompanyProviderSettings(
            baseUrl: baseUrl.trim(),
            bearerToken: token.trim(),
          );
        }
      }
      return null;
    } on MissingPluginException {
      // Fall through for tests or older macOS runners.
    }

    final baseUrl = await _showMacosPrompt(
      title: title,
      message: '$providerLabel base_url',
      defaultAnswer: initialSettings.baseUrl,
    );
    if (baseUrl == null) {
      return null;
    }
    final token = await _showMacosPrompt(
      title: title,
      message: '$subtitle\nexperimental_bearer_token',
      defaultAnswer: initialSettings.bearerToken,
      hiddenAnswer: true,
    );
    if (token == null) {
      return null;
    }
    return CompanyProviderSettings(
      baseUrl: baseUrl.trim(),
      bearerToken: token.trim(),
    );
  }

  Future<String?> _showMacosPrompt({
    required String title,
    required String message,
    required String defaultAnswer,
    bool hiddenAnswer = false,
  }) async {
    final hidden = hiddenAnswer ? ' with hidden answer' : '';
    final script = 'set response to display dialog ${jsonEncode(message)} '
        'with title ${jsonEncode(title)} '
        'default answer ${jsonEncode(defaultAnswer)}$hidden '
        'buttons {"Cancel", "OK"} default button "OK"\n'
        'text returned of response';
    final result = await Process.run('osascript', ['-e', script]);
    if (result.exitCode != 0) {
      return null;
    }
    return result.stdout.toString().trimRight();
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

  CompanyProviderSettings? parseResult(String content) {
    if (content.trim().isEmpty) {
      return null;
    }
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    final baseUrl = decoded['base_url'];
    final token = decoded['experimental_bearer_token'];
    if (baseUrl is! String || token is! String) {
      return null;
    }
    return CompanyProviderSettings(
      baseUrl: baseUrl.trim(),
      bearerToken: token.trim(),
    );
  }

  String buildPowerShellScript({
    required CompanyProviderSettings initialSettings,
    required String resultPath,
    required CodexThemeMode themeMode,
    String providerLabel = 'OPENAI',
    String title = 'Company provider',
    String subtitle = 'Edit ChatGPT OpenAI endpoint',
  }) {
    final dark = themeMode == CodexThemeMode.dark;
    final formBack = dark ? '#0f1210' : '#eee5d8';
    final surfaceBack = dark ? '#202421' : '#fffdf7';
    final titleBarBack = dark ? '#171b18' : '#f8f2e8';
    final titleColor = dark ? '#fff3d2' : '#203a37';
    final textColor = dark ? '#d8d0c1' : '#5f574d';
    final mutedText = dark ? '#9f988a' : '#897f70';
    final inputBack = dark ? '#151916' : '#ffffff';
    final inputText = dark ? '#fff3d2' : '#203a37';
    final borderColor = dark ? '#313b35' : '#dfd2bd';
    final accentColor = dark ? '#e5bb5d' : '#203a37';
    final buttonBack = dark ? '#e5bb5d' : '#203a37';
    final buttonBorder = dark ? '#e5bb5d' : '#182f2c';
    final buttonText = dark ? '#071412' : '#fffdf7';
    final closeHover = dark ? '#2d332e' : '#eadfce';
    return '''
\$logPath = Join-Path \$env:TEMP 'follow_codex_company_dialog.log'
try {
"START \$(Get-Date -Format o)" | Out-File -FilePath \$logPath -Encoding utf8 -Append
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

\$resultPath = '${_escapePowerShellSingleQuoted(resultPath)}'
\$initialBaseUrl = @'
${_escapeHereString(initialSettings.baseUrl)}
'@
\$initialToken = @'
${_escapeHereString(initialSettings.bearerToken)}
'@

\$form = New-Object System.Windows.Forms.Form
\$form.Text = '${_escapePowerShellSingleQuoted(title)}'
\$form.ClientSize = New-Object System.Drawing.Size(420, 222)
\$form.StartPosition = "CenterScreen"
\$form.FormBorderStyle = "None"
\$form.MaximizeBox = \$false
\$form.MinimizeBox = \$false
\$form.TopMost = \$true
\$form.ShowInTaskbar = \$true
\$form.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$formBack')

\$script:isDragging = \$false
\$script:dragStart = New-Object System.Drawing.Point(0, 0)
\$dragDown = {
  \$script:isDragging = \$true
  \$cursor = [System.Windows.Forms.Cursor]::Position
  \$script:dragStart = New-Object System.Drawing.Point((\$cursor.X - \$form.Location.X), (\$cursor.Y - \$form.Location.Y))
}
\$dragMove = {
  if (\$script:isDragging) {
    \$cursor = [System.Windows.Forms.Cursor]::Position
    \$form.Location = New-Object System.Drawing.Point((\$cursor.X - \$script:dragStart.X), (\$cursor.Y - \$script:dragStart.Y))
  }
}
\$dragUp = { \$script:isDragging = \$false }

\$surface = New-Object System.Windows.Forms.Panel
\$surface.Left = 0
\$surface.Top = 0
\$surface.Width = \$form.ClientSize.Width
\$surface.Height = \$form.ClientSize.Height
\$surface.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$surfaceBack')
\$surface.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
\$surface.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right

\$titleBar = New-Object System.Windows.Forms.Panel
\$titleBar.Left = 1
\$titleBar.Top = 1
\$titleBar.Width = \$form.ClientSize.Width - 2
\$titleBar.Height = 46
\$titleBar.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$titleBarBack')
\$titleBar.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
\$titleBar.Add_MouseDown(\$dragDown)
\$titleBar.Add_MouseMove(\$dragMove)
\$titleBar.Add_MouseUp(\$dragUp)

\$chip = New-Object System.Windows.Forms.Label
\$chip.Text = '${_escapePowerShellSingleQuoted(providerLabel)}'
\$chip.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$accentColor')
\$chip.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8, [System.Drawing.FontStyle]::Regular)
\$chip.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
\$chip.Left = 16
\$chip.Top = 11
\$chip.Width = 62
\$chip.Height = 22
\$chip.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$surfaceBack')
\$chip.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
\$chip.Add_MouseDown(\$dragDown)
\$chip.Add_MouseMove(\$dragMove)
\$chip.Add_MouseUp(\$dragUp)

\$title = New-Object System.Windows.Forms.Label
\$title.Text = '${_escapePowerShellSingleQuoted(title)}'
\$title.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$titleColor')
\$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5, [System.Drawing.FontStyle]::Regular)
\$title.Left = 90
\$title.Top = 8
\$title.Width = 245
\$title.Height = 22
\$title.Add_MouseDown(\$dragDown)
\$title.Add_MouseMove(\$dragMove)
\$title.Add_MouseUp(\$dragUp)

\$subtitle = New-Object System.Windows.Forms.Label
\$subtitle.Text = '${_escapePowerShellSingleQuoted(subtitle)}'
\$subtitle.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$mutedText')
\$subtitle.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Regular)
\$subtitle.Left = 90
\$subtitle.Top = 27
\$subtitle.Width = 245
\$subtitle.Height = 18
\$subtitle.Add_MouseDown(\$dragDown)
\$subtitle.Add_MouseMove(\$dragMove)
\$subtitle.Add_MouseUp(\$dragUp)

\$closeButton = New-Object System.Windows.Forms.Button
\$closeButton.Text = "x"
\$closeButton.Width = 26
\$closeButton.Height = 24
\$closeButton.Left = \$form.ClientSize.Width - 35
\$closeButton.Top = 8
\$closeButton.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Right
\$closeButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
\$closeButton.FlatAppearance.BorderSize = 0
\$closeButton.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$titleBarBack')
\$closeButton.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$mutedText')
\$closeButton.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9, [System.Drawing.FontStyle]::Regular)
\$closeButton.Add_MouseEnter({ \$closeButton.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$closeHover') })
\$closeButton.Add_MouseLeave({ \$closeButton.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$titleBarBack') })
\$closeButton.Add_Click({ \$form.Close() })

\$baseUrlLabel = New-Object System.Windows.Forms.Label
\$baseUrlLabel.Text = 'base_url'
\$baseUrlLabel.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$textColor')
\$baseUrlLabel.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8, [System.Drawing.FontStyle]::Regular)
\$baseUrlLabel.Left = 20
\$baseUrlLabel.Top = 56
\$baseUrlLabel.Width = 380
\$baseUrlLabel.Height = 19

\$baseUrlBox = New-Object System.Windows.Forms.TextBox
\$baseUrlBox.Text = \$initialBaseUrl.Trim()
\$baseUrlBox.Left = 20
\$baseUrlBox.Top = 77
\$baseUrlBox.Width = 380
\$baseUrlBox.Height = 26
\$baseUrlBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
\$baseUrlBox.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$inputBack')
\$baseUrlBox.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$inputText')
\$baseUrlBox.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Regular)

\$tokenLabel = New-Object System.Windows.Forms.Label
\$tokenLabel.Text = 'experimental_bearer_token'
\$tokenLabel.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$textColor')
\$tokenLabel.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8, [System.Drawing.FontStyle]::Regular)
\$tokenLabel.Left = 20
\$tokenLabel.Top = 116
\$tokenLabel.Width = 380
\$tokenLabel.Height = 19

\$tokenBox = New-Object System.Windows.Forms.TextBox
\$tokenBox.Text = \$initialToken.Trim()
\$tokenBox.Left = 20
\$tokenBox.Top = 137
\$tokenBox.Width = 380
\$tokenBox.Height = 26
\$tokenBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
\$tokenBox.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$inputBack')
\$tokenBox.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$inputText')
\$tokenBox.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Regular)

\$cancelButton = New-Object System.Windows.Forms.Button
\$cancelButton.Text = "Cancel"
\$cancelButton.Width = 66
\$cancelButton.Height = 26
\$cancelButton.Left = 250
\$cancelButton.Top = 184
\$cancelButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
\$cancelButton.FlatAppearance.BorderSize = 1
\$cancelButton.FlatAppearance.BorderColor = [System.Drawing.ColorTranslator]::FromHtml('$borderColor')
\$cancelButton.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$surfaceBack')
\$cancelButton.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$textColor')
\$cancelButton.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8, [System.Drawing.FontStyle]::Regular)
\$cancelButton.Add_Click({ \$form.Close() })

\$okButton = New-Object System.Windows.Forms.Button
\$okButton.Text = "Apply"
\$okButton.Width = 76
\$okButton.Height = 26
\$okButton.Left = 324
\$okButton.Top = 184
\$okButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
\$okButton.FlatAppearance.BorderSize = 1
\$okButton.FlatAppearance.BorderColor = [System.Drawing.ColorTranslator]::FromHtml('$buttonBorder')
\$okButton.BackColor = [System.Drawing.ColorTranslator]::FromHtml('$buttonBack')
\$okButton.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('$buttonText')
\$okButton.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8, [System.Drawing.FontStyle]::Regular)
\$okButton.Add_Click({
  \$result = [PSCustomObject]@{
    base_url = \$baseUrlBox.Text.Trim()
    experimental_bearer_token = \$tokenBox.Text.Trim()
  }
  \$result | ConvertTo-Json -Compress | Set-Content -Path \$resultPath -Encoding UTF8
  \$form.Close()
})

\$form.AcceptButton = \$okButton
\$form.CancelButton = \$cancelButton
\$titleBar.Controls.Add(\$chip)
\$titleBar.Controls.Add(\$title)
\$titleBar.Controls.Add(\$subtitle)
\$titleBar.Controls.Add(\$closeButton)
\$surface.Controls.Add(\$titleBar)
\$surface.Controls.Add(\$baseUrlLabel)
\$surface.Controls.Add(\$baseUrlBox)
\$surface.Controls.Add(\$tokenLabel)
\$surface.Controls.Add(\$tokenBox)
\$surface.Controls.Add(\$cancelButton)
\$surface.Controls.Add(\$okButton)
\$form.Controls.Add(\$surface)
\$form.Add_Shown({
  \$form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
  \$form.Activate()
  \$form.BringToFront()
  \$baseUrlBox.Focus()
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

  String _escapePowerShellSingleQuoted(String value) {
    return value.replaceAll("'", "''");
  }

  Future<File> _writeScriptFile({
    required CompanyProviderSettings initialSettings,
    required String resultPath,
    required CodexThemeMode themeMode,
    required String providerLabel,
    required String title,
    required String subtitle,
  }) async {
    final file = File(_scriptPath);
    await file.writeAsString(
      buildPowerShellScript(
        initialSettings: initialSettings,
        resultPath: resultPath,
        themeMode: themeMode,
        providerLabel: providerLabel,
        title: title,
        subtitle: subtitle,
      ),
      flush: true,
    );
    return file;
  }

  String get _scriptPath =>
      '${Directory.systemTemp.path}\\follow_codex_company_dialog.ps1';

  String get _resultPath =>
      '${Directory.systemTemp.path}\\follow_codex_company_dialog_result.json';
}
