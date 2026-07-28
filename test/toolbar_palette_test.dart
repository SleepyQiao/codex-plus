import 'package:flutter/gestures.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/company_accounts.dart';
import 'package:follow_codex/codex_profile_config.dart';
import 'package:follow_codex/codex_provider_sync.dart';
import 'package:follow_codex/codex_theme.dart';
import 'package:follow_codex/company_provider_dialog.dart';
import 'package:follow_codex/main.dart';
import 'package:follow_codex/svg_asset_icon.dart';
import 'package:follow_codex/toolbar_metrics.dart';
import 'package:follow_codex/toolbar_palette.dart';
import 'package:follow_codex/toolbar_state.dart';
import 'package:follow_codex/window_anchor.dart';

void main() {
  test('gateway log reader clears and reads only new gateway log lines',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('gateway_log_reader');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File('${tempDir.path}/follow_codex_gateway.log');
    await file.writeAsString('old line\n');
    final reader = GatewayLogReader(path: file.path);

    await reader.clear();
    expect(await file.readAsString(), '');

    await file.writeAsString('new call line\n', mode: FileMode.append);
    expect(await reader.readLatest(), 'new call line');
  });

  test('light toolbar background is pure white', () {
    expect(ToolbarPalette.light.shellTop, Colors.white);
    expect(ToolbarPalette.light.shellBottom, Colors.white);
    expect(ToolbarPalette.light.tooltipFill, Colors.white);
    expect(ToolbarPalette.light.toastFill, Colors.white);
    expect(ToolbarPalette.light.tooltipText, const Color(0xff203a37));
    expect(ToolbarPalette.light.toastText, const Color(0xff203a37));
  });

  test('dark hosts active color uses cyan instead of gold', () {
    expect(ToolbarPalette.light.activeFill, const Color(0xffe5bb5d));
    expect(ToolbarPalette.dark.activeFill, const Color(0xff4fd1c5));
    expect(ToolbarPalette.dark.activeIcon, const Color(0xff071412));
    expect(ToolbarPalette.dark.tooltipFill, ToolbarPalette.dark.shellBottom);
    expect(ToolbarPalette.dark.toastFill, ToolbarPalette.dark.shellBottom);
  });

  test('dark shell shadow is removed while floating shadows remain', () {
    expect(ToolbarPalette.dark.shellShadow, Colors.transparent);
    expect(ToolbarPalette.dark.floatingShadow, const Color(0x66232320));
    expect(ToolbarPalette.light.shellShadow, const Color(0x1c463a26));
    expect(ToolbarPalette.light.floatingShadow, const Color(0x1c463a26));
  });

  testWidgets('toolbar renders with dark palette colors', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    final decorated = tester.widget<Container>(
      find.byWidgetPredicate((widget) {
        if (widget is! Container) {
          return false;
        }
        final decoration = widget.decoration;
        return decoration is BoxDecoration &&
            decoration.gradient is LinearGradient;
      }).first,
    );
    final decoration = decorated.decoration! as BoxDecoration;
    final gradient = decoration.gradient! as LinearGradient;

    expect(gradient.colors, [
      ToolbarPalette.dark.shellTop,
      ToolbarPalette.dark.shellBottom,
    ]);
    expect(decoration.border, isA<Border>());
  });

  testWidgets('toolbar exits after an attached Codex window closes',
      (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: _ClosingCodexAnchor(),
          onCodexClosed: () {
            closed = true;
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 140));

    expect(closed, isTrue);
  });

  testWidgets('toolbar exits when the attached Codex handle is destroyed',
      (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: _DestroyedAttachedCodexAnchor(),
          onCodexClosed: () {
            closed = true;
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 260));

    expect(closed, isTrue);
  });

  testWidgets(
      'toolbar hides instead of moving when attached Codex is minimized',
      (tester) async {
    final anchor = _MinimizedAttachedCodexAnchor();
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: anchor,
          onCodexClosed: () {},
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 140));
    expect(anchor.moveCount, 1);

    await tester.pump(const Duration(milliseconds: 140));

    expect(anchor.hideCount, 1);
    expect(anchor.moveCount, 1);
  });

  testWidgets('toolbar moves before first show when Codex becomes usable',
      (tester) async {
    final events = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: _InitiallyHiddenAttachAnchor(events),
          onCodexClosed: () {},
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 140));

    expect(events.take(2).toList(), <String>['move', 'show']);
  });

  test('toolbar waits for first rendered frame before native show', () {
    final source = File('lib/main.dart').readAsStringSync();

    expect(source, contains('bool _firstFrameReadyForShow = false;'));
    expect(source, contains('addPostFrameCallback'));
    expect(source, contains('if (!_firstFrameReadyForShow)'));
    expect(source, isNot(contains('    _followCodexWindow();\r\n')));
    expect(source, isNot(contains('    _followCodexWindow();\n')));
  });

  testWidgets('toolbar includes deepseek glm and qwen buttons', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    expect(find.byType(ToolbarIconButton), findsNWidgets(9));
    final buttons = tester
        .widgetList<ToolbarIconButton>(
          find.byType(ToolbarIconButton),
        )
        .toList();
    expect(buttons[2].svgAssetPath, 'assets/icons/deepseek.svg');
    expect(buttons[3].svgAssetPath, 'assets/icons/chatglm.svg');
    expect(buttons[4].svgAssetPath, 'assets/icons/qwen.svg');
    expect(buttons[2].svgScale, 1);
    expect(buttons[3].svgScale, closeTo(0.8, 0.001));
    expect(buttons[4].svgScale, 1);
    expect(buttons[2].svgHasPlate, isFalse);
    expect(buttons[3].svgHasPlate, isFalse);
    expect(buttons[4].svgHasPlate, isFalse);
    expect(buttons[2].svgPlateColor, isNull);
    expect(buttons[3].svgPlateColor, isNull);
    expect(buttons[4].svgPlateColor, isNull);
    expect(buttons[2].svgIconColor, isNull);
    expect(buttons[3].svgIconColor, isNull);
    expect(buttons[4].svgIconColor, isNull);

    await tester.pumpAndSettle();
    final svgIcons = find.byType(SvgAssetIcon);
    expect(svgIcons, findsNWidgets(4));
    expect(
      tester.getSize(svgIcons.at(1)).width,
      closeTo((ToolbarMetrics.iconSize - 1) * 0.8, 0.001),
    );

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await gesture.addPointer(
      location: tester.getCenter(find.byType(ToolbarIconButton).at(2)),
    );
    await tester.pumpAndSettle();
    expect(find.text('DeepSeek'), findsNothing);

    await gesture
        .moveTo(tester.getCenter(find.byType(ToolbarIconButton).at(3)));
    await tester.pumpAndSettle();
    expect(find.text('GLM'), findsNothing);

    await gesture
        .moveTo(tester.getCenter(find.byType(ToolbarIconButton).at(4)));
    await tester.pumpAndSettle();
    expect(find.text('Qwen'), findsNothing);
  });

  testWidgets('right click sync button shows provider status panel',
      (tester) async {
    var requestedStatus = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(providerAutoSyncEnabled: true),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onShowProviderStatus: () {
            requestedStatus = true;
          },
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
          providerStatusVisible: true,
          providerStatus: const CodexProviderStatus(
            rawText: 'Codex 主目录: C:\\Users\\Administrator\\.codex\n'
                '当前 provider: OpenAI\n'
                '已配置的 provider: DeepSeek, GLM, OpenAI, Qwen, openai\n'
                '备份数量: 5 个（共 9.43 MB）\n'
                '备份根目录: C:\\Users\\Administrator\\.codex\\backups_state\\provider-sync\n'
                '\n'
                '会话文件分布:\n'
                '  活跃会话: OpenAI: 44 个\n'
                '  归档会话: OpenAI: 6 个\n'
                '  加密内容（活跃）: OpenAI: 23 个\n'
                '  加密内容（归档）: （无）\n'
                '\n'
                'SQLite 数据库状态:\n'
                '  活跃会话: OpenAI: 44 个\n'
                '  归档会话: OpenAI: 6 个',
            currentProvider: 'OpenAI',
            configuredProviders: ['DeepSeek', 'OpenAI'],
            sessionDistributions: [
              CodexProviderDistribution('活跃会话', 'OpenAI: 44 个'),
            ],
            sqliteDistributions: [
              CodexProviderDistribution('归档会话', 'OpenAI: 6 个'),
            ],
          ),
        ),
      ),
    );

    final buttons = tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .toList();
    expect(buttons[6].svgAssetPath, 'assets/icons/sync.svg');
    expect(buttons[6].activeGold, isTrue);
    expect(find.byKey(const ValueKey('provider-status-panel')), findsOneWidget);
    expect(find.textContaining('C:\\Users\\Administrator\\.codex'),
        findsOneWidget);
    expect(find.textContaining('9.43 MB'), findsOneWidget);
    expect(find.textContaining('OpenAI: 23'), findsOneWidget);
    expect(find.textContaining('SQLite'), findsOneWidget);

    await tester.tap(
      find.byType(ToolbarIconButton).at(6),
      buttons: kSecondaryMouseButton,
    );
    expect(requestedStatus, isTrue);
  });

  testWidgets('light provider status panel uses white ink surface',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProviderStatusPanel(
          palette: ToolbarPalette.light,
          loading: false,
          status: CodexProviderStatus(
            rawText: 'Current provider: OpenAI\nSQLite database status:',
            currentProvider: 'OpenAI',
            configuredProviders: ['OpenAI'],
            sessionDistributions: [],
            sqliteDistributions: [],
          ),
        ),
      ),
    );

    final panel = tester.widget<Container>(
      find.byKey(const ValueKey('provider-status-panel')),
    );
    final decoration = panel.decoration! as BoxDecoration;
    expect(decoration.color, Colors.white);

    final text = tester.widget<EditableText>(
      find.byType(EditableText),
    );
    expect(text.style.color, const Color(0xff203a37));
    expect(text.style.fontSize, 11.5);
  });

  testWidgets('left click closes provider status panel opened by right click',
      (tester) async {
    final syncSettings = _FakeProviderSyncSettingsStore(enabled: false);
    var statusCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          providerSyncSettingsStore: syncSettings,
          providerStatus: () async {
            statusCalls++;
            return const CodexProviderCommandResult(
              exitCode: 0,
              stdout: 'Current provider: OpenAI',
              stderr: '',
            );
          },
        ),
      ),
    );
    await tester.pump();

    await tester.tap(
      find.byType(ToolbarIconButton).at(6),
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    await tester.pump();

    expect(statusCalls, 1);
    expect(find.byKey(const ValueKey('provider-status-panel')), findsOneWidget);

    await tester.tap(find.byType(ToolbarIconButton).at(6));
    await tester.pump();

    expect(syncSettings.enabled, isTrue);
    expect(find.byKey(const ValueKey('provider-status-panel')), findsNothing);
  });

  testWidgets('right click model buttons shows model choice panel',
      (tester) async {
    ActiveModel? selectedProvider;
    String? selectedModel;
    ActiveModel? menuProvider;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            return ToolbarBar(
              state: const ToolbarState(),
              palette: ToolbarPalette.dark,
              onSelectPersonal: () {},
              onSelectCompany: () {},
              onSelectDeepSeek: () {},
              onShowDeepSeekModels: () =>
                  setState(() => menuProvider = ActiveModel.deepSeek),
              onSelectGlm: () {},
              onShowGlmModels: () =>
                  setState(() => menuProvider = ActiveModel.glm),
              onSelectQwen: () {},
              onShowQwenModels: () =>
                  setState(() => menuProvider = ActiveModel.qwen),
              onToggleHosts: () {},
              onToggleLogs: () {},
              onExit: () {},
              hostsTooltip: 'Hosts on',
              feedbackMessage: null,
              status: const ToolbarServiceStatus.running(port: 12345),
              gatewayLogText: '',
              logsVisible: false,
              modelMenuProvider: menuProvider,
              modelMenuModels: const ['glm-custom', 'glm-local'],
              selectedGatewayModel: 'glm-custom',
              onSelectGatewayModel: (provider, model) {
                selectedProvider = provider;
                selectedModel = model;
              },
            );
          },
        ),
      ),
    );

    await tester.tap(
      find.byType(ToolbarIconButton).at(3),
      buttons: kSecondaryMouseButton,
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('model-choice-panel')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('model-choice-panel'))).dy,
      closeTo(tester.getTopLeft(find.byType(ToolbarIconButton).at(3)).dy, 0.1),
    );
    final panel = tester.widget<Container>(
      find.byKey(const ValueKey('model-choice-panel')),
    );
    expect(panel.constraints!.minWidth, closeTo(174, 0.001));
    expect(panel.constraints!.maxWidth, closeTo(174, 0.001));
    expect(panel.constraints!.maxHeight, closeTo(420, 0.001));
    final decoration = panel.decoration! as BoxDecoration;
    expect((decoration.border! as Border).top.color.a, lessThan(0.5));

    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.byKey(const ValueKey('model-choice-check-glm-custom')),
        findsOneWidget);
    expect(find.text('glm-custom'), findsOneWidget);
    expect(find.text('glm-local'), findsOneWidget);
    expect(find.text('glm-5.2'), findsNothing);
    final selectedItem = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('model-choice-item-glm-custom')),
    );
    final selectedDecoration = selectedItem.decoration! as BoxDecoration;
    expect(selectedDecoration.color!.a, greaterThan(0.35));
    final selectedText = tester.widget<Text>(find.text('glm-custom'));
    expect(selectedText.style!.color, Colors.white);
    final checkRight = tester
        .getTopRight(
            find.byKey(const ValueKey('model-choice-check-glm-custom')))
        .dx;
    final textLeft = tester.getTopLeft(find.text('glm-custom')).dx;
    expect(textLeft - checkRight, greaterThanOrEqualTo(6));

    final beforeHover = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('model-choice-item-glm-local')),
    );
    final beforeDecoration = beforeHover.decoration! as BoxDecoration;
    expect(beforeDecoration.color, Colors.transparent);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(
        location: tester.getCenter(find.text('glm-local')));
    await tester.pump(const Duration(milliseconds: 200));

    final afterHover = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('model-choice-item-glm-local')),
    );
    final afterDecoration = afterHover.decoration! as BoxDecoration;
    expect(afterDecoration.color, isNot(Colors.transparent));
    expect(afterDecoration.color!.a, lessThan(0.2));

    await tester.tap(find.text('glm-local'));
    await tester.pump();

    expect(selectedProvider, ActiveModel.glm);
    expect(selectedModel, 'glm-local');
    expect(find.byType(FeedbackToast), findsOneWidget);
    final toast = tester.widget<FeedbackToast>(find.byType(FeedbackToast));
    expect(toast.message, isNull);
  });

  testWidgets(
      'model choice panel hides when another toolbar button is selected',
      (tester) async {
    ActiveModel? menuProvider;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            void hideMenu() => setState(() => menuProvider = null);

            return ToolbarBar(
              state: const ToolbarState(),
              palette: ToolbarPalette.dark,
              onSelectPersonal: hideMenu,
              onSelectCompany: hideMenu,
              onSelectDeepSeek: hideMenu,
              onShowDeepSeekModels: () =>
                  setState(() => menuProvider = ActiveModel.deepSeek),
              onSelectGlm: hideMenu,
              onShowGlmModels: () =>
                  setState(() => menuProvider = ActiveModel.glm),
              onSelectQwen: hideMenu,
              onShowQwenModels: () =>
                  setState(() => menuProvider = ActiveModel.qwen),
              onToggleHosts: hideMenu,
              onToggleLogs: hideMenu,
              onExit: hideMenu,
              hostsTooltip: 'Hosts on',
              feedbackMessage: null,
              status: const ToolbarServiceStatus.running(port: 12345),
              gatewayLogText: '',
              logsVisible: false,
              modelMenuProvider: menuProvider,
              selectedGatewayModel: 'glm-4.5',
              onSelectGatewayModel: (provider, model) {},
            );
          },
        ),
      ),
    );

    Future<void> openGlmMenu() async {
      await tester.tap(
        find.byType(ToolbarIconButton).at(3),
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('model-choice-panel')), findsOneWidget);
    }

    await openGlmMenu();
    await tester.tap(find.byType(ToolbarIconButton).at(0));
    await tester.pump();
    expect(find.byKey(const ValueKey('model-choice-panel')), findsNothing);

    await openGlmMenu();
    await tester.tap(find.byType(ToolbarIconButton).at(4));
    await tester.pump();
    expect(find.byKey(const ValueKey('model-choice-panel')), findsNothing);

    await openGlmMenu();
    await tester.tap(find.byType(ToolbarIconButton).at(5));
    await tester.pump();
    expect(find.byKey(const ValueKey('model-choice-panel')), findsNothing);
  });

  testWidgets('model buttons invoke gateway selection callbacks',
      (tester) async {
    var selected = '';
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () => selected = 'deepseek',
          onSelectGlm: () => selected = 'glm',
          onSelectQwen: () => selected = 'qwen',
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.failed(),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    await tester.tap(find.byType(ToolbarIconButton).at(3));
    await tester.pump();
    expect(selected, 'glm');

    await tester.tap(find.byType(ToolbarIconButton).at(4));
    await tester.pump();
    expect(selected, 'qwen');
  });

  testWidgets('right click model button does not invoke left click callback',
      (tester) async {
    var selected = '';
    var openedMenu = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () => selected = 'deepseek',
          onSelectGlm: () => selected = 'glm',
          onShowGlmModels: () => openedMenu = true,
          onSelectQwen: () => selected = 'qwen',
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.failed(),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    await tester.tap(
      find.byType(ToolbarIconButton).at(3),
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();

    expect(openedMenu, isTrue);
    expect(selected, isEmpty);
  });

  test('toolbar button gates primary action by pointer button', () {
    final source = File('lib/main.dart').readAsStringSync();

    expect(source, contains('PointerDownEvent'));
    expect(source, contains('kPrimaryMouseButton'));
    expect(source, contains('_lastPointerWasPrimary'));
  });

  testWidgets('right click company button shows account panel', (tester) async {
    var visible = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            return ToolbarBar(
              state: const ToolbarState(),
              palette: ToolbarPalette.dark,
              onSelectPersonal: () {},
              onSelectCompany: () {},
              onShowCompanyAccounts: () => setState(() => visible = true),
              onSelectDeepSeek: () {},
              onSelectGlm: () {},
              onSelectQwen: () {},
              onToggleHosts: () {},
              onToggleLogs: () {},
              onExit: () {},
              hostsTooltip: 'Hosts on',
              feedbackMessage: null,
              status: const ToolbarServiceStatus.running(port: 12345),
              gatewayLogText: '',
              logsVisible: false,
              companyAccountsVisible: visible,
              companyAccountSession: const CompanyAccountSession(
                email: 'admin@sub2api.local',
                password: 'lyld.888',
                accessToken: 'token-1',
              ),
              companyAccounts: const [
                CompanyAccount(
                  id: 'acct-1',
                  name: '',
                  email: '',
                  requests: 507,
                  tokens: 44500000,
                  balanceA: 48.43,
                  balanceU: 48.43,
                  window: '',
                  usagePercent: 0,
                  remaining: '',
                  currentConcurrency: 4,
                  concurrency: 20,
                  usageWindows: [
                    CompanyUsageWindow(
                      label: '5h',
                      usagePercent: 12,
                      remaining: '3h 59m',
                      requests: 1401,
                      tokens: 148085685,
                      balanceA: 133.9361526,
                      balanceU: 133.9361526,
                    ),
                    CompanyUsageWindow(
                      label: '7d',
                      usagePercent: 90,
                      remaining: '4d 23h',
                      requests: 13221,
                      tokens: 1618099526,
                      balanceA: 2069.10500545,
                      balanceU: 2069.10500545,
                    ),
                    CompanyUsageWindow(
                      label: '1d',
                      usagePercent: 100,
                      remaining: '0m',
                    ),
                  ],
                ),
                CompanyAccount(
                  id: 'acct-2',
                  name: '',
                  email: '',
                  requests: 0,
                  tokens: 0,
                  balanceA: 0,
                  balanceU: 0,
                  window: '',
                  usagePercent: 0,
                  remaining: '',
                  usageWindows: [],
                ),
              ],
              onCompanyLogin: (email, password) {},
            );
          },
        ),
      ),
    );

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onSecondaryTap
        ?.call();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    expect(find.byKey(const ValueKey('company-account-panel')), findsOneWidget);
    final panel = tester.widget<Container>(
      find.byKey(const ValueKey('company-account-panel')),
    );
    expect(panel.constraints?.maxWidth, lessThanOrEqualTo(310));
    expect(panel.padding, const EdgeInsets.fromLTRB(6, 12, 6, 12));
    final panelDecoration = panel.decoration! as BoxDecoration;
    expect(panelDecoration.color, ToolbarPalette.dark.tooltipFill);
    expect(find.byKey(const ValueKey('company-account-refresh')), findsNothing);
    expect(find.byKey(const ValueKey('company-account-email')), findsNothing);
    expect(
        find.byKey(const ValueKey('company-account-password')), findsNothing);
    expect(find.byKey(const ValueKey('company-account-login')), findsNothing);
    expect(find.text('1.4K req'), findsOneWidget);
    expect(find.text('148.1M'), findsOneWidget);
    expect(find.text('A \$133.94'), findsOneWidget);
    expect(find.text('U \$133.94'), findsOneWidget);
    expect(find.text('13.2K req'), findsOneWidget);
    expect(find.text('1.6B'), findsOneWidget);
    expect(find.text('A \$2069.11'), findsOneWidget);
    expect(find.text('U \$2069.11'), findsOneWidget);
    expect(find.text('507 req'), findsOneWidget);
    expect(find.text('44.5M'), findsOneWidget);
    expect(find.text('5h'), findsOneWidget);
    expect(find.text('12%'), findsOneWidget);
    expect(find.text('3h 59m'), findsOneWidget);
    expect(find.text('7d'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('4d 23h'), findsOneWidget);
    expect(find.text('1d'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('0 req'), findsOneWidget);
    expect(find.text('0'), findsWidgets);
    expect(find.text('A \$0.00'), findsOneWidget);
    expect(find.text('U \$0.00'), findsOneWidget);
    final fullWindow = tester.widget<CompanyUsageWindowRow>(
      find.byKey(const ValueKey('company-usage-window-1d')),
    );
    expect(fullWindow.statusColor, const Color(0xffff5d5d));
    final metricText = tester.widget<Text>(find.text('1.4K req'));
    expect(metricText.style?.fontSize, 9);
    expect(metricText.style?.fontWeight, FontWeight.w400);
    expect(metricText.style?.color, const Color(0xff9ca3af));
    final badgeText = tester.widget<Text>(find.text('7d'));
    expect(badgeText.style?.fontSize, 10);
    expect(badgeText.style?.fontWeight, FontWeight.w500);
    expect(badgeText.style?.color, const Color(0xff6ee7b7));
    final sevenDayBadge = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('7d'),
            matching: find.byType(Container),
          )
          .first,
    );
    final sevenDayDecoration = sevenDayBadge.decoration! as BoxDecoration;
    expect(sevenDayBadge.constraints?.minWidth, 32);
    expect(sevenDayBadge.constraints?.maxHeight, 20);
    expect(sevenDayDecoration.color, const Color(0x66064e3b));
    final accountRows = tester
        .widgetList<CompanyAccountRow>(find.byType(CompanyAccountRow))
        .toList();
    expect(accountRows.last.bottomPadding, 0);
    final usageRows = tester
        .widgetList<CompanyUsageWindowRow>(find.byType(CompanyUsageWindowRow))
        .toList();
    expect(usageRows.last.bottomPadding, 0);
  });

  testWidgets('light company account panel uses reference content colors',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CompanyAccountPanel(
          visible: true,
          palette: ToolbarPalette.light,
          session: CompanyAccountSession(
            email: 'admin@sub2api.local',
            password: 'lyld.888',
            accessToken: 'token-1',
          ),
          accounts: [
            CompanyAccount(
              id: 'acct-1',
              name: '',
              requests: 18,
              tokens: 2100000,
              balanceA: 2.51,
              balanceU: 2.51,
              window: '',
              usagePercent: 0,
              remaining: '',
              usageWindows: [
                CompanyUsageWindow(
                  label: '5h',
                  usagePercent: 0,
                  remaining: '现在',
                  requests: 18,
                  tokens: 2100000,
                  balanceA: 2.51,
                  balanceU: 2.51,
                ),
                CompanyUsageWindow(
                  label: '7d',
                  usagePercent: 0,
                  remaining: '现在',
                  requests: 18,
                  tokens: 2100000,
                  balanceA: 2.51,
                  balanceU: 2.51,
                ),
              ],
            ),
          ],
          loading: false,
        ),
      ),
    );

    final panel = tester.widget<Container>(
      find.byKey(const ValueKey('company-account-panel')),
    );
    final panelDecoration = panel.decoration! as BoxDecoration;
    expect(panelDecoration.color, Colors.white);

    final metricText = tester.widget<Text>(find.text('18 req').first);
    expect(metricText.style?.color, const Color(0xff64748b));
    final metricPill = tester.widget<Container>(
      find
          .ancestor(
              of: find.text('18 req').first, matching: find.byType(Container))
          .first,
    );
    expect(metricPill.decoration, isNull);

    final fiveHourText = tester.widget<Text>(find.text('5h'));
    expect(fiveHourText.style?.color, const Color(0xff4338ca));
    final fiveHourBadge = tester.widget<Container>(
      find
          .ancestor(of: find.text('5h'), matching: find.byType(Container))
          .first,
    );
    final fiveHourDecoration = fiveHourBadge.decoration! as BoxDecoration;
    expect(fiveHourDecoration.color, const Color(0xffe0e7ff));

    final sevenDayText = tester.widget<Text>(find.text('7d'));
    expect(sevenDayText.style?.color, const Color(0xff047857));
    final sevenDayBadge = tester.widget<Container>(
      find
          .ancestor(of: find.text('7d'), matching: find.byType(Container))
          .first,
    );
    final sevenDayDecoration = sevenDayBadge.decoration! as BoxDecoration;
    expect(sevenDayDecoration.color, const Color(0xffd1fae5));

    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator).first,
    );
    expect(progress.backgroundColor, const Color(0xffe5e7eb));

    final percentText = tester.widget<Text>(find.text('0%').first);
    expect(percentText.style?.color, const Color(0xff64748b));
    final remainingText = tester.widget<Text>(find.text('现在').first);
    expect(remainingText.style?.color, const Color(0xff64748b));
  });

  testWidgets('company usage ranking is collapsed until trigger is tapped',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CompanyAccountPanel(
          visible: true,
          palette: ToolbarPalette.dark,
          session: CompanyAccountSession(
            email: 'admin@sub2api.local',
            password: 'lyld.888',
            accessToken: 'token-1',
          ),
          accounts: [
            CompanyAccount(
              id: '1',
              name: 'Sub API',
              requests: 0,
              tokens: 0,
              balanceA: 0,
              balanceU: 0,
              window: '',
              usagePercent: 0,
              remaining: '',
            ),
          ],
          usageRanking: [
            CompanyUsageRankingEntry(
              apiKeyId: '22',
              name: 'top-cost',
              todayActualCost: 8.5,
              totalActualCost: 65.74,
              lastUsedLabel: '2m ago',
            ),
          ],
          loading: false,
        ),
      ),
    );

    expect(find.text('Today\'s usage ranking'), findsOneWidget);
    expect(find.text('top-cost'), findsNothing);

    await tester
        .tap(find.byKey(const ValueKey('company-usage-ranking-toggle')));
    await tester.pump();

    expect(find.text('top-cost'), findsOneWidget);
    expect(find.text('2m ago'), findsOneWidget);
  });

  testWidgets('company usage ranking colors the top three rank badges',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CompanyAccountPanel(
          visible: true,
          palette: ToolbarPalette.dark,
          session: CompanyAccountSession(
            email: 'admin@sub2api.local',
            password: 'lyld.888',
            accessToken: 'token-1',
          ),
          accounts: [
            CompanyAccount(
              id: '1',
              name: 'Sub API',
              requests: 0,
              tokens: 0,
              balanceA: 0,
              balanceU: 0,
              window: '',
              usagePercent: 0,
              remaining: '',
            ),
          ],
          usageRanking: [
            CompanyUsageRankingEntry(
              apiKeyId: '1',
              name: 'first',
              todayActualCost: 30,
              totalActualCost: 100,
              lastUsedLabel: '2m ago',
            ),
            CompanyUsageRankingEntry(
              apiKeyId: '2',
              name: 'second',
              todayActualCost: 20,
              totalActualCost: 80,
              lastUsedLabel: '18m ago',
            ),
            CompanyUsageRankingEntry(
              apiKeyId: '3',
              name: 'third',
              todayActualCost: 10,
              totalActualCost: 60,
              lastUsedLabel: '1h ago',
            ),
          ],
          loading: false,
        ),
      ),
    );

    await tester
        .tap(find.byKey(const ValueKey('company-usage-ranking-toggle')));
    await tester.pump();

    final firstBadge = tester.widget<Container>(
      find.byKey(const ValueKey('company-usage-ranking-rank-1')),
    );
    final secondBadge = tester.widget<Container>(
      find.byKey(const ValueKey('company-usage-ranking-rank-2')),
    );
    final thirdBadge = tester.widget<Container>(
      find.byKey(const ValueKey('company-usage-ranking-rank-3')),
    );

    expect((firstBadge.decoration! as BoxDecoration).color,
        const Color(0xfff6c85f));
    expect((secondBadge.decoration! as BoxDecoration).color,
        const Color(0xffc4ccd8));
    expect((thirdBadge.decoration! as BoxDecoration).color,
        const Color(0xffc98d5b));
    expect(find.text('2m ago'), findsOneWidget);
    expect(find.text('18m ago'), findsOneWidget);
    expect(find.text('1h ago'), findsOneWidget);
  });

  testWidgets('company usage ranking shows ten entries when expanded',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CompanyAccountPanel(
          visible: true,
          palette: ToolbarPalette.dark,
          session: const CompanyAccountSession(
            email: 'admin@sub2api.local',
            password: 'lyld.888',
            accessToken: 'token-1',
          ),
          accounts: const [
            CompanyAccount(
              id: '1',
              name: 'Sub API',
              requests: 0,
              tokens: 0,
              balanceA: 0,
              balanceU: 0,
              window: '',
              usagePercent: 0,
              remaining: '',
            ),
          ],
          usageRanking: [
            for (var index = 1; index <= 11; index++)
              CompanyUsageRankingEntry(
                apiKeyId: '$index',
                name: 'rank-$index',
                todayActualCost: 100 - index.toDouble(),
                totalActualCost: 100,
                lastUsedLabel: '1 分钟前',
              ),
          ],
          loading: false,
        ),
      ),
    );

    await tester
        .tap(find.byKey(const ValueKey('company-usage-ranking-toggle')));
    await tester.pump();

    expect(find.byKey(const ValueKey('company-usage-ranking-rank-10')),
        findsOneWidget);
    expect(find.text('rank-10'), findsOneWidget);
    expect(find.byKey(const ValueKey('company-usage-ranking-rank-11')),
        findsNothing);
    expect(find.text('rank-11'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('company-account-panel')),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
  });

  testWidgets('toolbar starts with status server disabled', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ToolbarShell(),
      ),
    );
    await tester.pump();

    final dot = tester.widget<ServiceStatusDot>(find.byType(ServiceStatusDot));
    expect(dot.status.running, isFalse);
    expect(dot.status.port, isNull);
  });

  testWidgets('toolbar shell clears logs and keeps refreshing while panel open',
      (tester) async {
    final reader = _FakeGatewayLogReader(['first', 'second']);
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(gatewayLogReader: reader),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(ToolbarIconButton).at(7));
    await tester.pump();
    expect(reader.clearCount, 1);
    expect(find.text('first'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('second'), findsOneWidget);

    await tester.tap(find.byType(ToolbarIconButton).at(7));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(reader.readCount, 2);
  });

  testWidgets('company account panel refreshes on open and every 30 seconds',
      (tester) async {
    final store = _FakeCompanyAccountStore(
      const CompanyAccountSession(
        email: 'admin@sub2api.local',
        password: 'lyld.888',
        accessToken: 'token-1',
      ),
    );
    final client = _FakeCompanyAccountClient(store);
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          companyAccountStore: store,
          companyAccountClient: client,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
        ),
      ),
    );
    await tester.pump();

    final companyButton = tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT');
    expect(companyButton.onSecondaryTap, isNotNull);
    companyButton.onSecondaryTap?.call();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));

    expect(store.readCount, greaterThan(0));
    expect(client.fetchCount, 1);
    expect(find.text('1 req'), findsOneWidget);

    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    expect(client.fetchCount, 2);
    expect(find.text('2 req'), findsOneWidget);

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onSecondaryTap
        ?.call();
    await tester.pump();
    await tester.pump(const Duration(seconds: 30));

    expect(client.fetchCount, 2);
  });

  testWidgets('company account panel shows login form after auth failure',
      (tester) async {
    final store = _FakeCompanyAccountStore(
      const CompanyAccountSession(
        email: 'admin@sub2api.local',
        password: 'lyld.888',
        accessToken: 'stale-token',
      ),
    );
    final client = _FailingCompanyAccountClient(store);
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          companyAccountStore: store,
          companyAccountClient: client,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
        ),
      ),
    );
    await tester.pump();

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onSecondaryTap
        ?.call();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    expect(find.text('Login failed: HTTP 401'), findsOneWidget);
    expect(find.byKey(const ValueKey('company-account-email')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('company-account-password')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('company-account-login')), findsOneWidget);
  });

  testWidgets('company provider button does not open duplicate dialogs',
      (tester) async {
    final dialog = _FakeCompanyProviderDialog();
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          companyProviderDialog: dialog,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
        ),
      ),
    );
    await tester.pump();

    final companyButton = tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT');
    companyButton.onPressed();
    companyButton.onPressed();
    await tester.pump(const Duration(milliseconds: 100));

    expect(dialog.showCount, 1);

    dialog.completeNext(null);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    companyButton.onPressed();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(dialog.showCount, 2);
  });

  testWidgets('company provider apply syncs before restarting Codex',
      (tester) async {
    final dialog = _FakeCompanyProviderDialog();
    final repository = _FakeProfileRepository();
    final events = <String>[];
    var exitCount = 0;
    final anchor = _RestartClosingCodexAnchor(events);
    final syncSettings = _FakeProviderSyncSettingsStore(enabled: true);
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: anchor,
          companyProviderDialog: dialog,
          profileRepository: repository,
          providerSyncSettingsStore: syncSettings,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
          providerSync: () async {
            events.add('sync');
            return const CodexProviderCommandResult(
              exitCode: 0,
              stdout: 'synced',
              stderr: '',
            );
          },
          startCodex: () {
            events.add('start-codex');
          },
          onCodexClosed: () {
            exitCount += 1;
          },
        ),
      ),
    );
    await tester.pump();

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onPressed();
    await tester.pump();
    dialog.completeNext(
      const CompanyProviderSettings(
        baseUrl: 'http://new-company.test',
        bearerToken: 'new-token',
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(events, <String>['sync', 'close-codex', 'start-codex']);
    expect(exitCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('company provider apply restarts Codex without toolbar exit',
      (tester) async {
    final dialog = _FakeCompanyProviderDialog();
    final repository = _FakeProfileRepository();
    final events = <String>[];
    final anchor = _RestartClosingCodexAnchor(events);
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: anchor,
          companyProviderDialog: dialog,
          profileRepository: repository,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
          startCodex: () {
            events.add('start-codex');
          },
          onCodexClosed: () {
            events.add('toolbar-exit');
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onPressed();
    await tester.pump();
    dialog.completeNext(
      const CompanyProviderSettings(
        baseUrl: 'http://new-company.test',
        bearerToken: 'new-token',
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(events, <String>['close-codex', 'start-codex']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('company provider cancel does not restart toolbar',
      (tester) async {
    final dialog = _FakeCompanyProviderDialog();
    var restartCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          companyProviderDialog: dialog,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
          onRestartRequested: () {
            restartCount += 1;
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onPressed();
    await tester.pump();
    dialog.completeNext(null);
    await tester.pump(const Duration(milliseconds: 100));

    expect(restartCount, 0);
  });

  testWidgets('model provider apply syncs before restarting Codex',
      (tester) async {
    final dialog = _FakeCompanyProviderDialog();
    final repository = _FakeProfileRepository();
    final settingsStore = _FakeModelGatewaySettingsStore();
    final events = <String>[];
    var exitCount = 0;
    final anchor = _RestartClosingCodexAnchor(events);
    final syncSettings = _FakeProviderSyncSettingsStore(enabled: true);
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          anchor: anchor,
          companyProviderDialog: dialog,
          profileRepository: repository,
          modelGatewaySettingsStore: settingsStore,
          providerSyncSettingsStore: syncSettings,
          providerSync: () async {
            events.add('sync');
            return const CodexProviderCommandResult(
              exitCode: 0,
              stdout: 'synced',
              stderr: '',
            );
          },
          startCodex: () {
            events.add('start-codex');
          },
          onCodexClosed: () {
            exitCount += 1;
          },
        ),
      ),
    );
    await tester.pump();

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'DeepSeek')
        .onPressed();
    await tester.pump();
    dialog.completeNext(
      const CompanyProviderSettings(
        baseUrl: 'https://api.deepseek.com',
        bearerToken: 'deep-token',
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(events, <String>['sync', 'close-codex', 'start-codex']);
    expect(exitCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('company provider apply failure does not restart toolbar',
      (tester) async {
    final dialog = _FakeCompanyProviderDialog();
    final repository = _FakeProfileRepository(failApplyCompany: true);
    var restartCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarShell(
          companyProviderDialog: dialog,
          profileRepository: repository,
          companyEndpointSettings: const CompanyProviderSettings(
            baseUrl: 'http://company.test',
            bearerToken: '',
          ),
          onRestartRequested: () {
            restartCount += 1;
          },
        ),
      ),
    );
    await tester.pump();

    tester
        .widgetList<ToolbarIconButton>(find.byType(ToolbarIconButton))
        .singleWhere((button) => button.tooltip == 'Company GPT')
        .onPressed();
    await tester.pump();
    dialog.completeNext(
      const CompanyProviderSettings(
        baseUrl: 'http://new-company.test',
        bearerToken: 'new-token',
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(restartCount, 0);
  });

  testWidgets('model buttons keep a selected visual state', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(activeSelection: ActiveSelection.glm),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    var buttons = tester
        .widgetList<ToolbarIconButton>(
          find.byType(ToolbarIconButton),
        )
        .toList();
    expect(buttons[0].selected, isFalse);
    expect(buttons[1].selected, isFalse);
    expect(buttons[2].selected, isFalse);
    expect(buttons[3].selected, isTrue);
    expect(buttons[4].selected, isFalse);

    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(activeSelection: ActiveSelection.qwen),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    buttons = tester
        .widgetList<ToolbarIconButton>(
          find.byType(ToolbarIconButton),
        )
        .toList();
    expect(buttons[0].selected, isFalse);
    expect(buttons[1].selected, isFalse);
    expect(buttons[2].selected, isFalse);
    expect(buttons[3].selected, isFalse);
    expect(buttons[4].selected, isTrue);
  });

  testWidgets('first five toolbar buttons render as a single selection group',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(activeSelection: ActiveSelection.company),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    final buttons = tester
        .widgetList<ToolbarIconButton>(
          find.byType(ToolbarIconButton),
        )
        .toList();
    expect(buttons[0].selected, isFalse);
    expect(buttons[1].selected, isTrue);
    expect(buttons[2].selected, isFalse);
    expect(buttons[3].selected, isFalse);
    expect(buttons[4].selected, isFalse);
  });

  testWidgets('tooltip text is vertically centered in a stable bubble',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ToolbarIconButton(
            tooltip: 'Company GPT',
            palette: ToolbarPalette.dark,
            paths: const [],
            onPressed: () {},
          ),
        ),
      ),
    );

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await gesture.addPointer(
      location: tester.getCenter(find.byType(ToolbarIconButton)),
    );
    await tester.pumpAndSettle();

    final tooltipContainer = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Company GPT'),
            matching: find.byType(Container),
          )
          .first,
    );

    expect(
      tooltipContainer.constraints,
      const BoxConstraints(
        minHeight: ToolbarMetrics.tooltipHeight,
        maxWidth: ToolbarMetrics.tooltipMaxWidth,
      ),
    );

    final centers = tester
        .widgetList<Center>(
          find.ancestor(
            of: find.text('Company GPT'),
            matching: find.byType(Center),
          ),
        )
        .where((center) => center.widthFactor == 1);
    expect(centers.length, 1);

    final text = tester.widget<Text>(find.text('Company GPT'));
    expect(text.textAlign, TextAlign.center);
    expect(text.style?.height, 1);
  });

  testWidgets('feedback toast keeps extra distance from toolbar',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: 'Company config applied.',
          status: const ToolbarServiceStatus.failed(),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    final positioned = tester.widget<Positioned>(
      find
          .ancestor(
            of: find.byType(FeedbackToast),
            matching: find.byType(Positioned),
          )
          .first,
    );

    expect(
      positioned.left,
      ToolbarMetrics.buttonSize + ToolbarMetrics.toastGap,
    );
  });

  testWidgets('service status renders a green or red dot', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    var dot = tester.widget<ServiceStatusDot>(find.byType(ServiceStatusDot));
    expect(dot.status.running, isTrue);
    expect(dot.status.port, 12345);
    expect(find.byType(Tooltip), findsNothing);
    final positionedDot = tester.widget<Positioned>(
      find
          .ancestor(
            of: find.byType(ServiceStatusDot),
            matching: find.byType(Positioned),
          )
          .first,
    );
    expect(positionedDot.top, 0);

    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.failed(),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    dot = tester.widget<ServiceStatusDot>(find.byType(ServiceStatusDot));
    expect(dot.status.running, isFalse);
  });

  testWidgets('status tooltip is pinned to the right of the status dot',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 60154),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await gesture.addPointer(
      location: tester.getCenter(find.byType(ServiceStatusDot)),
    );
    await tester.pumpAndSettle();

    expect(find.text('OK'), findsOneWidget);
    expect(find.text('PORT:60154'), findsOneWidget);
    final positionedTooltip = tester.widget<Positioned>(
      find
          .ancestor(
            of: find.byType(StatusTooltip),
            matching: find.byType(Positioned),
          )
          .first,
    );

    expect(
      positionedTooltip.left,
      ToolbarMetrics.width + ToolbarMetrics.statusTooltipGap,
    );
    expect(positionedTooltip.top, 0);

    final align = tester.widget<Align>(
      find
          .ancestor(
            of: find.text('PORT:60154'),
            matching: find.byType(Align),
          )
          .first,
    );
    expect(align.alignment, Alignment.centerLeft);
    expect(align.widthFactor, 1);
    expect(align.heightFactor, 1);
  });

  testWidgets('status tooltip shows an offline badge when server failed',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.failed(),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await gesture.addPointer(
      location: tester.getCenter(find.byType(ServiceStatusDot)),
    );
    await tester.pumpAndSettle();

    expect(find.text('OFF'), findsOneWidget);
    expect(find.text('Status server failed'), findsOneWidget);
  });

  testWidgets('status dot keeps breathing room above the first toolbar button',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {},
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: '',
          logsVisible: false,
        ),
      ),
    );

    final shellPosition = tester.widget<Positioned>(
      find
          .ancestor(
            of: find.byType(ToolbarIconButton).first,
            matching: find.byType(Positioned),
          )
          .first,
    );

    expect(shellPosition.top, ToolbarMetrics.statusTopInset);
  });

  testWidgets('log button sits above exit and toggles a scrollable panel',
      (tester) async {
    var logsVisible = true;
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarBar(
          state: const ToolbarState(),
          palette: ToolbarPalette.dark,
          onSelectPersonal: () {},
          onSelectCompany: () {},
          onSelectDeepSeek: () {},
          onSelectGlm: () {},
          onSelectQwen: () {},
          onToggleHosts: () {},
          onToggleLogs: () {
            logsVisible = !logsVisible;
          },
          onExit: () {},
          hostsTooltip: 'Hosts on',
          feedbackMessage: null,
          status: const ToolbarServiceStatus.running(port: 12345),
          gatewayLogText: 'line one\nlatest gateway line',
          logsVisible: true,
        ),
      ),
    );

    final buttons = tester
        .widgetList<ToolbarIconButton>(
          find.byType(ToolbarIconButton),
        )
        .toList();
    expect(buttons, hasLength(9));
    expect(buttons[6].tooltip, 'Auto sync on');
    expect(buttons[7].tooltip, 'Gateway log');
    expect(buttons[8].tooltip, 'Exit');
    expect(find.byType(GatewayLogPanel), findsOneWidget);
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(find.textContaining('latest gateway line'), findsOneWidget);
    final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(scrollbar.thumbVisibility, isTrue);
    expect(scrollbar.trackVisibility, isFalse);
    expect(scrollbar.controller, isNotNull);
    final scrollbarTheme = tester.widget<ScrollbarTheme>(
      find
          .ancestor(
            of: find.byType(Scrollbar),
            matching: find.byType(ScrollbarTheme),
          )
          .first,
    );
    final thumbColor = scrollbarTheme.data.thumbColor?.resolve(<WidgetState>{});
    expect(thumbColor, const Color(0xffffd36a));
    expect(scrollbarTheme.data.trackColor, isNull);
    expect(scrollbarTheme.data.trackBorderColor, isNull);
    expect(scrollbarTheme.data.thickness?.resolve(<WidgetState>{}), 5);
    final scrollView = tester.widget<SingleChildScrollView>(
      find
          .descendant(
            of: find.byType(GatewayLogPanel),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    expect(scrollView.controller, same(scrollbar.controller));
    final panelContainer = tester.widget<Container>(
      find.byKey(const ValueKey('gateway-log-panel-body')),
    );
    expect(
        panelContainer.constraints?.maxHeight, ToolbarMetrics.logPanelHeight);
    expect(find.byKey(const ValueKey('gateway-log-resize-handle')),
        findsOneWidget);

    await tester.tap(find.byType(ToolbarIconButton).at(7));
    await tester.pump();

    expect(logsVisible, isFalse);
  });

  testWidgets('gateway log panel height can be resized by dragging the handle',
      (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: GatewayLogPanel(
                visible: true,
                text: List.filled(80, 'log line').join('\n'),
                palette: ToolbarPalette.dark,
              ),
            ),
          ],
        ),
      ),
    );

    double panelHeight() {
      return tester
          .getSize(
            find.byKey(const ValueKey('gateway-log-panel-body')),
          )
          .height;
    }

    final before = panelHeight();
    await tester.drag(
      find.byKey(const ValueKey('gateway-log-resize-handle')),
      const Offset(0, 80),
    );
    await tester.pumpAndSettle();

    expect(panelHeight(), greaterThan(before));
  });
}

class _ClosingCodexAnchor extends CodexWindowAnchor {
  var _lookups = 0;

  @override
  Future<int?> findCurrentProcessWindow() async {
    return 10;
  }

  @override
  Future<int?> findCodexWindow() async {
    _lookups += 1;
    return _lookups == 1 ? 20 : null;
  }

  @override
  Future<bool> isUsableTargetWindow(int? hwnd) async {
    return hwnd != null;
  }

  @override
  Future<bool> hasAnyCodexWindow() async {
    return false;
  }

  @override
  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    return const WindowBounds(left: 0, top: 0, right: 900, bottom: 700);
  }

  @override
  Future<void> moveWindow(
    int hwnd,
    ToolbarPlacement placement, {
    required int afterWindow,
  }) async {}

  @override
  Future<void> hideWindow(int hwnd) async {}

  @override
  Future<void> showWindow(int hwnd) async {}
}

class _DestroyedAttachedCodexAnchor extends CodexWindowAnchor {
  var _lookups = 0;

  @override
  Future<int?> findCurrentProcessWindow() async {
    return 10;
  }

  @override
  Future<int?> findCodexWindow() async {
    _lookups += 1;
    return _lookups == 1 ? 20 : null;
  }

  @override
  Future<bool> isWindowAlive(int hwnd) async {
    return _lookups <= 1;
  }

  @override
  Future<bool> isUsableTargetWindow(int? hwnd) async {
    return hwnd != null;
  }

  @override
  Future<bool> hasAnyCodexWindow() async {
    return true;
  }

  @override
  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    return const WindowBounds(left: 0, top: 0, right: 900, bottom: 700);
  }

  @override
  Future<void> moveWindow(
    int hwnd,
    ToolbarPlacement placement, {
    required int afterWindow,
  }) async {}

  @override
  Future<void> hideWindow(int hwnd) async {}

  @override
  Future<void> showWindow(int hwnd) async {}
}

class _MinimizedAttachedCodexAnchor extends CodexWindowAnchor {
  var _lookups = 0;
  var moveCount = 0;
  var hideCount = 0;

  @override
  Future<int?> findCurrentProcessWindow() async {
    return 10;
  }

  @override
  Future<int?> findCodexWindow() async {
    _lookups += 1;
    return 20;
  }

  @override
  Future<bool> isWindowAlive(int hwnd) async {
    return hwnd == 20;
  }

  @override
  Future<bool> isUsableTargetWindow(int? hwnd) async {
    return hwnd == 20 && _lookups == 1;
  }

  @override
  Future<bool> hasAnyCodexWindow() async {
    return true;
  }

  @override
  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    if (_lookups > 1) {
      return const WindowBounds(
        left: -32000,
        top: -32000,
        right: -31200,
        bottom: -31400,
      );
    }
    return const WindowBounds(left: 0, top: 0, right: 900, bottom: 700);
  }

  @override
  Future<void> moveWindow(
    int hwnd,
    ToolbarPlacement placement, {
    required int afterWindow,
  }) async {
    moveCount++;
  }

  @override
  Future<void> hideWindow(int hwnd) async {
    hideCount++;
  }

  @override
  Future<void> showWindow(int hwnd) async {}
}

class _InitiallyHiddenAttachAnchor extends CodexWindowAnchor {
  _InitiallyHiddenAttachAnchor(this.events);

  final List<String> events;

  @override
  Future<int?> findCurrentProcessWindow() async {
    return 10;
  }

  @override
  Future<int?> findCodexWindow() async {
    return 20;
  }

  @override
  Future<bool> isWindowAlive(int hwnd) async {
    return true;
  }

  @override
  Future<bool> isUsableTargetWindow(int? hwnd) async {
    return hwnd == 20;
  }

  @override
  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    return const WindowBounds(left: 0, top: 0, right: 900, bottom: 700);
  }

  @override
  Future<void> moveWindow(
    int hwnd,
    ToolbarPlacement placement, {
    required int afterWindow,
  }) async {
    events.add('move');
  }

  @override
  Future<void> showWindow(int hwnd) async {
    events.add('show');
  }
}

class _RestartClosingCodexAnchor extends CodexWindowAnchor {
  _RestartClosingCodexAnchor(this.events);

  final List<String> events;
  var _codexClosed = false;

  @override
  Future<int?> findCurrentProcessWindow() async {
    return 10;
  }

  @override
  Future<int?> findCodexWindow() async {
    return _codexClosed ? null : 20;
  }

  @override
  Future<bool> isWindowAlive(int hwnd) async {
    return hwnd == 20 && !_codexClosed;
  }

  @override
  Future<bool> isUsableTargetWindow(int? hwnd) async {
    return hwnd != null && !_codexClosed;
  }

  @override
  Future<bool> hasAnyCodexWindow() async {
    return !_codexClosed;
  }

  @override
  Future<bool> closeWindow(int hwnd) async {
    if (hwnd != 20 || _codexClosed) {
      return false;
    }
    events.add('close-codex');
    _codexClosed = true;
    return true;
  }

  @override
  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    if (_codexClosed) {
      return null;
    }
    return const WindowBounds(left: 0, top: 0, right: 900, bottom: 700);
  }

  @override
  Future<void> moveWindow(
    int hwnd,
    ToolbarPlacement placement, {
    required int afterWindow,
  }) async {}

  @override
  Future<void> hideWindow(int hwnd) async {}

  @override
  Future<void> showWindow(int hwnd) async {}
}

class _FakeGatewayLogReader extends GatewayLogReader {
  _FakeGatewayLogReader(this._values);

  final List<String> _values;
  int clearCount = 0;
  int readCount = 0;

  @override
  Future<void> clear() async {
    clearCount++;
  }

  @override
  Future<String> readLatest() async {
    final index = readCount < _values.length ? readCount : _values.length - 1;
    readCount++;
    return _values[index];
  }
}

class _FakeProviderSyncSettingsStore extends CodexProviderSyncSettingsStore {
  _FakeProviderSyncSettingsStore({required this.enabled})
      : super(path: 'unused');

  bool enabled;

  @override
  Future<bool> readEnabled() async {
    return enabled;
  }

  @override
  Future<void> writeEnabled(bool enabled) async {
    this.enabled = enabled;
  }
}

class _FakeCompanyAccountStore extends CompanyAccountStore {
  _FakeCompanyAccountStore(this.session) : super(configPath: 'unused');

  CompanyAccountSession session;
  int readCount = 0;

  @override
  Future<CompanyAccountSession> read() async {
    readCount++;
    return session;
  }

  @override
  Future<void> write(CompanyAccountSession session) async {
    this.session = session;
  }
}

class _FakeCompanyAccountClient extends CompanyAccountClient {
  _FakeCompanyAccountClient(CompanyAccountStore store) : super(store: store);

  int fetchCount = 0;

  @override
  Future<CompanyAccountsResult> fetchAccounts({
    required CompanyProviderSettings settings,
  }) async {
    fetchCount++;
    return CompanyAccountsResult(
      session: const CompanyAccountSession(
        email: 'admin@sub2api.local',
        password: 'lyld.888',
        accessToken: 'token-1',
      ),
      accounts: [
        CompanyAccount(
          id: '1',
          name: 'codex pro',
          requests: fetchCount,
          tokens: 0,
          balanceA: 0,
          balanceU: 0,
          window: '',
          usagePercent: 0,
          remaining: '',
          usageWindows: [
            CompanyUsageWindow(
              label: '5h',
              usagePercent: 1,
              remaining: '1h',
              requests: fetchCount,
              tokens: 0,
              balanceA: 0,
              balanceU: 0,
            ),
          ],
        ),
      ],
    );
  }
}

class _FailingCompanyAccountClient extends CompanyAccountClient {
  _FailingCompanyAccountClient(this.fakeStore) : super(store: fakeStore);

  final _FakeCompanyAccountStore fakeStore;

  @override
  Future<CompanyAccountsResult> fetchAccounts({
    required CompanyProviderSettings settings,
  }) async {
    await fakeStore.write(
      CompanyAccountSession(
        email: fakeStore.session.email,
        password: fakeStore.session.password,
      ),
    );
    throw const CompanyAccountException('Login failed: HTTP 401');
  }
}

class _FakeCompanyProviderDialog extends CompanyProviderDialog {
  int showCount = 0;
  Completer<CompanyProviderSettings?>? _pending;

  @override
  Future<CompanyProviderSettings?> show({
    required CompanyProviderSettings initialSettings,
    required CodexThemeMode themeMode,
    String providerLabel = 'OPENAI',
    String title = 'Company provider',
    String subtitle = 'Edit Codex OpenAI endpoint',
  }) {
    showCount++;
    _pending = Completer<CompanyProviderSettings?>();
    return _pending!.future;
  }

  void completeNext(CompanyProviderSettings? settings) {
    _pending?.complete(settings);
    _pending = null;
  }
}

class _FakeProfileRepository extends CodexProfileRepository {
  _FakeProfileRepository({this.failApplyCompany = false})
      : super(configPath: 'unused', backupRoot: 'unused');

  final bool failApplyCompany;

  @override
  Future<CompanyProviderSettings> readCompanySettings() async {
    return const CompanyProviderSettings(
      baseUrl: 'http://company.test',
      bearerToken: '',
    );
  }

  @override
  Future<void> applyCompany(CompanyProviderSettings settings) async {
    if (failApplyCompany) {
      throw Exception('apply failed');
    }
  }

  @override
  Future<void> applyModelGateway(
    ModelGatewaySettings settings, {
    required String gatewayBaseUrl,
  }) async {}
}

class _FakeModelGatewaySettingsStore extends ModelGatewaySettingsStore {
  _FakeModelGatewaySettingsStore() : super(configPath: 'unused');

  ModelGatewaySettings settings = ModelGatewaySettings.defaultsFor(
    ActiveModel.deepSeek,
  );

  @override
  Future<ModelGatewaySettings> read(ActiveModel provider) async {
    return settings;
  }

  @override
  Future<void> write(ModelGatewaySettings settings) async {
    this.settings = settings;
  }
}
