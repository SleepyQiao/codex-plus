import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'company_accounts.dart';
import 'codex_chat_skin.dart';
import 'skin_package.dart';
import 'company_provider_dialog.dart';
import 'codex_startup.dart';
import 'codex_provider_sync.dart';
import 'codex_theme.dart';
import 'codex_profile_config.dart';
import 'restart_diagnostics.dart';
import 'hosts_feedback_dialog.dart';
import 'hosts_toggler.dart';
import 'pet_animation.dart';
import 'lucide_icon.dart';
import 'status_server.dart';
import 'svg_asset_icon.dart';
import 'toolbar_metrics.dart';
import 'toolbar_palette.dart';
import 'toolbar_state.dart';
import 'window_anchor.dart';

void _ignoreTap() {}

class _ProviderSyncFailure implements Exception {
  const _ProviderSyncFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await const CodexStartupBootstrap().run();
  runApp(const FollowCodexApp());
}

class FollowCodexApp extends StatelessWidget {
  const FollowCodexApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      home: ToolbarShell(
        restartDiagnostics: RestartDiagnostics(),
        showModelButtons: false,
      ),
    );
  }
}

class ToolbarShell extends StatefulWidget {
  const ToolbarShell({
    super.key,
    this.gatewayLogReader = const ChatGptLogReader(),
    this.companyAccountStore,
    this.companyAccountClient,
    this.companyEndpointSettings,
    this.companyProviderDialog = const CompanyProviderDialog(),
    this.profileRepository,
    this.modelGatewaySettingsStore,
    this.anchor,
    this.onCodexClosed,
    this.onRestartRequested,
    this.providerSyncSettingsStore,
    this.toolbarSelectionStore,
    this.providerSync,
    this.startCodex,
    this.petAnimationSettingsStore,
    this.petAnimationModeStore,
    this.petOverlayController,
    this.petLogReader,
    this.chatSkinController,
    this.restartDiagnostics = const RestartDiagnostics.disabled(),
    this.showModelButtons = true,
  });

  final LogReader gatewayLogReader;
  final CompanyAccountStore? companyAccountStore;
  final CompanyAccountClient? companyAccountClient;
  final CompanyProviderSettings? companyEndpointSettings;
  final CompanyProviderDialog companyProviderDialog;
  final CodexProfileRepository? profileRepository;
  final ModelGatewaySettingsStore? modelGatewaySettingsStore;
  final CodexWindowAnchor? anchor;
  final FutureOr<void> Function()? onCodexClosed;
  final FutureOr<void> Function()? onRestartRequested;
  final CodexProviderSyncSettingsStore? providerSyncSettingsStore;
  final ToolbarSelectionStore? toolbarSelectionStore;
  final Future<CodexProviderCommandResult> Function()? providerSync;
  final FutureOr<void> Function()? startCodex;
  final PetAnimationSettingsStore? petAnimationSettingsStore;
  final PetAnimationModeStore? petAnimationModeStore;
  final PetOverlayController? petOverlayController;
  final Future<String> Function()? petLogReader;
  final CodexChatSkinController? chatSkinController;
  final RestartDiagnostics restartDiagnostics;
  final bool showModelButtons;

  @override
  State<ToolbarShell> createState() => _ToolbarShellState();
}

class _ToolbarShellState extends State<ToolbarShell> {
  static const _codexWindowStablePolls = 8;
  static final RegExp _macosChatGptProcessPattern = RegExp(
    r'/(?:ChatGPT|Codex)\.app/Contents/MacOS/(?:ChatGPT|Codex)(?:\s|$)',
  );

  late final CodexWindowAnchor _anchor;
  final _feedbackDialog = const HostsFeedbackDialog();
  late final CompanyProviderDialog _companyProviderDialog;
  final _hostsToggler = HostsToggler();
  late final CodexProfileRepository _profileRepository;
  late final CodexProviderSyncSettingsStore _providerSyncSettingsStore;
  final _providerSyncRunner = const CodexProviderSyncRunner();
  late final RestartDiagnostics _restartDiagnostics;
  late final ModelGatewaySettingsStore _modelGatewaySettingsStore;
  late final ToolbarSelectionStore _toolbarSelectionStore;
  late final CompanyAccountStore _companyAccountStore;
  late final CompanyAccountClient _companyAccountClient;
  late final PetAnimationSettingsStore _petAnimationSettingsStore;
  late final PetAnimationModeStore _petAnimationModeStore;
  late final PetOverlayController _petOverlayController;
  late final CodexChatSkinController _chatSkinController;
  late final ChatSkinPackageCatalog _chatSkinPackageCatalog;
  late final ChatSkinSelectionStore _chatSkinSelectionStore;
  late final CodexTurnMonitor _petTurnMonitor;
  final _statusServer = ModelGatewayServer(
    settings: DeepSeekProviderSettings.defaults,
  );
  final _themeReader = CodexThemeReader();
  double get _toolbarHeight => ToolbarMetrics.heightForItemCount(
        widget.showModelButtons
            ? ToolbarMetrics.itemCount + 3
            : ToolbarMetrics.itemCount,
      );

  ToolbarState _toolbarState = const ToolbarState();
  CodexThemeMode _themeMode = CodexThemeMode.light;
  String _hostsTooltip = 'Hosts on';
  ToolbarServiceStatus _serviceStatus = const ToolbarServiceStatus.failed();
  String? _feedbackMessage;
  Timer? _feedbackTimer;
  Timer? _followTimer;
  Timer? _logRefreshTimer;
  Timer? _companyAccountRefreshTimer;
  Timer? _petTurnTimer;
  StreamSubscription<CodexThemeMode>? _themeSubscription;
  int? _toolbarWindow;
  int? _attachedCodexWindow;
  int? _candidateCodexWindow;
  int _candidateCodexWindowPolls = 0;
  bool _toolbarVisible = false;
  bool _exiting = false;
  bool _hiddenToStatusItem = false;
  bool _restartingCodex = false;
  bool _followInProgress = false;
  bool _hasAttachedCodexWindow = false;
  bool _logsVisible = false;
  bool _providerStatusVisible = false;
  bool _providerStatusLoading = false;
  bool _macosScreenCapturePrompted = false;
  bool _petAnimationEnabled = false;
  bool _petTaskInProgress = false;
  bool _petHuntVisible = false;
  bool _petAnimationMenuVisible = false;
  bool _testToolsMenuVisible = false;
  bool _chatSkinMenuVisible = false;
  List<ChatSkinPackage> _chatSkinPackages = const [];
  PetAnimationMode _petAnimationMode = PetAnimationMode.catChasesMouse;
  CodexProviderStatus? _providerStatus;
  final Set<String> _openProviderDialogKeys = <String>{};
  bool _companyAccountsVisible = false;
  bool _companyAccountsLoading = false;
  ActiveModel? _modelMenuProvider;
  String? _selectedGatewayModel;
  List<String> _modelMenuModels = const [];
  CompanyAccountSession _companyAccountSession = CompanyAccountSession.empty;
  List<CompanyAccount> _companyAccounts = const [];
  List<CompanyUsageRankingEntry> _companyUsageRanking = const [];
  String? _companyAccountMessage;
  String _gatewayLogText = 'Gateway log is empty.';

  @override
  void initState() {
    super.initState();
    _restartDiagnostics = widget.restartDiagnostics;
    _anchor = widget.anchor ?? CodexWindowAnchor();
    _profileRepository = widget.profileRepository ?? CodexProfileRepository();
    _modelGatewaySettingsStore =
        widget.modelGatewaySettingsStore ?? ModelGatewaySettingsStore();
    _companyProviderDialog = widget.companyProviderDialog;
    _providerSyncSettingsStore =
        widget.providerSyncSettingsStore ?? CodexProviderSyncSettingsStore();
    _toolbarSelectionStore =
        widget.toolbarSelectionStore ?? ToolbarSelectionStore();
    _companyAccountStore = widget.companyAccountStore ?? CompanyAccountStore();
    _companyAccountClient = widget.companyAccountClient ??
        CompanyAccountClient(
          store: _companyAccountStore,
        );
    _petAnimationSettingsStore =
        widget.petAnimationSettingsStore ?? PetAnimationSettingsStore();
    _petAnimationModeStore =
        widget.petAnimationModeStore ?? PetAnimationModeStore();
    _petOverlayController =
        widget.petOverlayController ?? const PetOverlayController();
    _chatSkinController =
        widget.chatSkinController ?? CodexChatSkinController();
    _chatSkinPackageCatalog = ChatSkinPackageCatalog();
    _chatSkinSelectionStore = ChatSkinSelectionStore();
    _petTurnMonitor = CodexTurnMonitor(
      widget.petLogReader ?? CodexSessionEventReader().readLatest,
    );
    _anchor.setStatusItemMenuActionHandler(_handleStatusItemMenuAction);
    _followTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _followCodexWindow(),
    );
    _followCodexWindow();
    _syncHostsState();
    _syncProviderAutoSyncState();
    unawaited(_syncStatusItemMenu());
    unawaited(_restorePetAnimationState());
    unawaited(_restorePetAnimationMode());
    unawaited(_restoreStartupSelectionState());
    unawaited(_loadChatSkinPackages());
    _themeSubscription = _themeReader.watch().listen((themeMode) {
      if (!mounted) {
        return;
      }
      setState(() {
        _themeMode = themeMode;
      });
    });
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _followTimer?.cancel();
    _logRefreshTimer?.cancel();
    _companyAccountRefreshTimer?.cancel();
    _petTurnTimer?.cancel();
    unawaited(_petOverlayController.hide());
    _themeSubscription?.cancel();
    _anchor.setStatusItemMenuActionHandler(null);
    unawaited(_statusServer.stop());
    super.dispose();
  }

  Future<void> _exitToolbar() async {
    if (_exiting) {
      return;
    }
    _hideModelMenu();
    _hideCompanyAccounts();
    if (Platform.isMacOS) {
      _hiddenToStatusItem = true;
      if (_petHuntVisible) {
        await _hidePetHunt();
      }
      final toolbarWindow =
          _toolbarWindow ?? await _anchor.findCurrentProcessWindow();
      _toolbarWindow = toolbarWindow;
      await _syncStatusItemMenu();
      await _anchor.hideToStatusItem(toolbarWindow ?? 0);
      _toolbarVisible = false;
      return;
    }
    _exiting = true;
    await _statusServer.stop();
    exit(0);
  }

  Future<void> _showToolbarFromStatusItem() async {
    if (_exiting) {
      return;
    }
    _hiddenToStatusItem = false;
    final toolbarWindow =
        _toolbarWindow ?? await _anchor.findCurrentProcessWindow();
    _toolbarWindow = toolbarWindow;
    if (toolbarWindow == null) {
      return;
    }
    await _anchor.showWindow(toolbarWindow);
    _toolbarVisible = true;
    await _followCodexWindow();
  }

  Future<void> _handleStatusItemMenuAction(String action) async {
    if (action == 'showToolbar') {
      await _showToolbarFromStatusItem();
      return;
    }
    if (!mounted) {
      return;
    }
    switch (action) {
      case 'personal':
        await _selectProfile(ActiveProfile.personal);
        break;
      case 'company':
        await _selectProfile(ActiveProfile.company);
        break;
      case 'companyAccounts':
        await _toggleCompanyAccounts();
        break;
      case 'deepSeek':
        await _applyDeepSeekProfile();
        break;
      case 'deepSeekModels':
        await _toggleModelMenu(ActiveModel.deepSeek);
        break;
      case 'glm':
        await _applyGlmProfile();
        break;
      case 'glmModels':
        await _toggleModelMenu(ActiveModel.glm);
        break;
      case 'qwen':
        await _applyQwenProfile();
        break;
      case 'qwenModels':
        await _toggleModelMenu(ActiveModel.qwen);
        break;
      case 'hosts':
        await _toggleHosts();
        break;
      case 'autoSync':
        await _toggleProviderAutoSync();
        break;
      case 'providerStatus':
        await _toggleProviderStatusPanel();
        break;
      case 'petHunt':
        await _togglePetAnimation();
        break;
      case 'petMode':
        _togglePetAnimationMenu();
        break;
      case 'testToolbarMenu':
        await _applyTestToolbarMenu();
        break;
      case 'chatSkinMenu':
        _toggleChatSkinMenu();
        break;
      case 'restoreDefaultChatSkin':
        await _restoreDefaultChatSkin();
        break;
      case 'gatewayLog':
        await _toggleGatewayLogs();
        break;
      default:
        if (action.startsWith('chatSkinPackage:')) {
          await _selectChatSkinPackageById(
            action.substring('chatSkinPackage:'.length),
          );
        }
    }
  }

  Future<void> _handleCodexClosed() async {
    if (_exiting) {
      return;
    }
    final onCodexClosed = widget.onCodexClosed;
    if (onCodexClosed != null) {
      await onCodexClosed();
      return;
    }
    _attachedCodexWindow = null;
    _hasAttachedCodexWindow = false;
    unawaited(_hidePetHunt());
    _resetCodexWindowCandidate();
    if (_toolbarWindow != null && _toolbarVisible) {
      await _anchor.hideWindow(_toolbarWindow!);
      _toolbarVisible = false;
    }
    _showFeedback('ChatGPT 已关闭');
  }

  Future<void> _hideToolbarForRestart() async {
    _resetCodexWindowCandidate();
    final toolbarWindow = _toolbarWindow;
    if (toolbarWindow != null && _toolbarVisible) {
      await _anchor.hideWindow(toolbarWindow);
      _toolbarVisible = false;
    }
  }

  Future<void> _restartCodexAfterApply(
    Future<void> Function() applyChanges,
  ) async {
    if (_exiting || _restartingCodex) {
      await _restartDiagnostics.record('restart_ignored', {
        'exiting': _exiting,
        'restart_in_progress': _restartingCodex,
      });
      return;
    }
    _hideModelMenu();
    _hideCompanyAccounts();

    _restartingCodex = true;
    var chatGptClosed = false;
    var chatGptStarted = false;
    final startedAt = DateTime.now();
    final autoSyncEnabled = _toolbarState.providerAutoSyncEnabled ||
        (widget.providerSyncSettingsStore != null &&
            await _providerSyncSettingsStore.readEnabled());
    try {
      await _restartDiagnostics.record('restart_begin', {
        'auto_sync_enabled': autoSyncEnabled,
        'attached_window': _attachedCodexWindow,
      });
      await _restartDiagnostics.record('config_apply_started');
      await applyChanges();
      await _restartDiagnostics.record('config_written');
      if (autoSyncEnabled) {
        final result =
            await (widget.providerSync?.call() ?? _providerSyncRunner.sync());
        if (!result.success) {
          throw _ProviderSyncFailure(result.displayText);
        }
        await _restartDiagnostics.record('provider_sync_succeeded');
        _showFeedback('Provider records synced.');
      }
      await _hideToolbarForRestart();
      if (Platform.isMacOS && widget.startCodex == null) {
        final scheduled = await _scheduleMacosChatGptRestart();
        if (!scheduled) {
          throw Exception('ChatGPT restart helper could not be started');
        }
        chatGptClosed = true;
        chatGptStarted = true;
        await _restartDiagnostics.record('restart_handed_to_helper');
        return;
      }
      chatGptClosed = await _closeAttachedCodexWindow();
      await _restartDiagnostics.record('close_completed', {
        'closed': chatGptClosed,
      });
      if (!chatGptClosed) {
        throw Exception('ChatGPT process did not exit');
      }
      // Electron may keep helper processes alive briefly after its main app
      // exits. Let LaunchServices observe the completed shutdown first.
      if (Platform.isMacOS && widget.startCodex == null) {
        await Future<void>.delayed(const Duration(milliseconds: 750));
      }
      await _startChatGpt();
      chatGptStarted = true;
      await _restartDiagnostics.record('restart_succeeded', {
        'elapsed_ms': DateTime.now().difference(startedAt).inMilliseconds,
      });
    } catch (error) {
      await _restartDiagnostics.record('restart_failed', {
        'error': error.toString(),
        'closed': chatGptClosed,
        'started': chatGptStarted,
        'elapsed_ms': DateTime.now().difference(startedAt).inMilliseconds,
      });
      stderr.writeln('Failed to apply changes and restart ChatGPT: $error');
      _showFeedback(
        error is _ProviderSyncFailure
            ? 'Sync failed'
            : 'ChatGPT restart failed',
      );
      if (chatGptClosed && !chatGptStarted) {
        try {
          await _restartDiagnostics.record('recovery_start_attempt');
          await _startChatGpt();
          chatGptStarted = true;
          await _restartDiagnostics.record('recovery_start_succeeded');
        } catch (restartError) {
          await _restartDiagnostics.record('recovery_start_failed', {
            'error': restartError.toString(),
          });
          stderr
              .writeln('Failed to recover ChatGPT after apply: $restartError');
        }
      }
    } finally {
      if (!chatGptClosed || !chatGptStarted) {
        _restartingCodex = false;
      }
    }
  }

  Future<void> _startChatGpt() async {
    final startCodex = widget.startCodex;
    if (startCodex != null) {
      await startCodex();
    } else {
      await _startCodex();
    }
  }

  Future<void> _startCodex() async {
    if (Platform.isMacOS) {
      await _restartDiagnostics.record('launch_begin');
      final started = await CodexStartupBootstrap.openMacosChatGPT(
        (executable, arguments) async {
          final commandStartedAt = DateTime.now();
          final result = await Process.run(
            executable,
            arguments,
            runInShell: true,
          );
          await _restartDiagnostics.record('launch_command', {
            'executable': executable,
            'arguments': arguments,
            'exit_code': result.exitCode,
            'elapsed_ms':
                DateTime.now().difference(commandStartedAt).inMilliseconds,
          });
          if (result.exitCode != 0 && result.stderr.toString().isNotEmpty) {
            stderr.writeln(
              'ChatGPT launch attempt failed: '
              '$executable ${arguments.join(' ')}\n${result.stderr}',
            );
          }
          return result.exitCode;
        },
      );
      if (!started) {
        await _restartDiagnostics.record('launch_rejected');
        throw Exception('ChatGPT launch command failed');
      }
      if (!await _waitForCodexWindowStart()) {
        await _restartDiagnostics.record('window_wait_timed_out');
        throw Exception('ChatGPT window did not appear after launch');
      }
      await _restartDiagnostics.record('window_detected');
      return;
    }
    if (!Platform.isWindows) {
      return;
    }
    await Process.start(
      'explorer.exe',
      const <String>['shell:AppsFolder\\${CodexStartupBootstrap.chatgptAppId}'],
      mode: ProcessStartMode.detached,
    );
  }

  Future<bool> _waitForCodexWindowStart() async {
    for (var attempt = 0; attempt < 100; attempt += 1) {
      final window = await _anchor.findCodexWindow();
      if (await _anchor.isUsableTargetWindow(window)) {
        await _restartDiagnostics.record('window_found', {
          'attempt': attempt + 1,
          'window': window,
        });
        return true;
      }
      if (attempt == 0 || attempt == 24 || attempt == 49 || attempt == 74) {
        await _restartDiagnostics.record('window_waiting', {
          'attempt': attempt + 1,
          'window': window,
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return false;
  }

  Future<bool> _closeAttachedCodexWindow() async {
    var attachedCodexWindow = _attachedCodexWindow;
    await _restartDiagnostics.record('close_begin', {
      'attached_window': attachedCodexWindow,
    });
    if (attachedCodexWindow == null ||
        !await _anchor.isWindowAlive(attachedCodexWindow)) {
      attachedCodexWindow = await _anchor.findCodexWindow();
      await _restartDiagnostics.record('close_window_lookup', {
        'window': attachedCodexWindow,
      });
    }
    if (attachedCodexWindow == null ||
        !await _anchor.isWindowAlive(attachedCodexWindow)) {
      if (!await _anchor.hasAnyCodexProcess()) {
        await _restartDiagnostics.record('close_no_process_found');
        return true;
      }
      final terminateRequested = await _anchor.terminateChatGPTProcess();
      await _restartDiagnostics.record('close_terminate_requested', {
        'accepted': terminateRequested,
      });
      return _ensureChatGptExited();
    }

    final closeRequested = await _anchor.closeWindow(attachedCodexWindow);
    await _restartDiagnostics.record('close_window_requested', {
      'window': attachedCodexWindow,
      'accepted': closeRequested,
    });
    if (!closeRequested) {
      final forceWindow = await _anchor.terminateWindowProcess(
        attachedCodexWindow,
      );
      await _restartDiagnostics.record('close_window_force_requested', {
        'window': attachedCodexWindow,
        'accepted': forceWindow,
      });
      if (!forceWindow) {
        final terminateRequested = await _anchor.terminateChatGPTProcess();
        await _restartDiagnostics.record('close_terminate_requested', {
          'accepted': terminateRequested,
        });
      }
      return _ensureChatGptExited();
    }

    for (var attempt = 0; attempt < 25; attempt += 1) {
      if (!await _anchor.isWindowAlive(attachedCodexWindow) ||
          !await _anchor.hasAnyCodexWindow()) {
        return _ensureChatGptExited();
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final forceWindow = await _anchor.terminateWindowProcess(
      attachedCodexWindow,
    );
    await _restartDiagnostics.record('close_window_force_requested', {
      'window': attachedCodexWindow,
      'accepted': forceWindow,
    });
    if (!forceWindow) {
      final terminateRequested = await _anchor.terminateChatGPTProcess();
      await _restartDiagnostics.record('close_terminate_requested', {
        'accepted': terminateRequested,
      });
    }
    return _ensureChatGptExited();
  }

  Future<bool> _ensureChatGptExited() async {
    if (await _waitForCodexProcessExit()) {
      await _restartDiagnostics.record('process_exit_confirmed');
      return true;
    }
    final forceRequested = await _anchor.forceTerminateChatGPTProcess();
    await _restartDiagnostics.record('process_force_terminate_requested', {
      'accepted': forceRequested,
    });
    final exited = await _waitForCodexProcessExit();
    await _restartDiagnostics.record('process_force_exit_completed', {
      'exited': exited,
    });
    return exited;
  }

  Future<bool> _waitForCodexProcessExit() async {
    for (var attempt = 0; attempt < 25; attempt += 1) {
      final running = await _runAnchorBool(
        'has_any_process',
        _anchor.hasAnyCodexProcess(),
      );
      if (running == null) {
        return false;
      }
      if (!running) {
        await _restartDiagnostics.record('process_absent', {
          'attempt': attempt + 1,
        });
        return true;
      }
      if (attempt == 0 || attempt == 24) {
        await _restartDiagnostics.record('process_still_running', {
          'attempt': attempt + 1,
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return false;
  }

  Future<bool?> _runAnchorBool(
    String operation,
    Future<bool> request,
  ) async {
    try {
      return await request.timeout(const Duration(seconds: 1));
    } on TimeoutException {
      await _restartDiagnostics.record('native_operation_timed_out', {
        'operation': operation,
      });
      return null;
    } catch (error) {
      await _restartDiagnostics.record('native_operation_failed', {
        'operation': operation,
        'error': error.toString(),
      });
      return null;
    }
  }

  Future<List<int>> _macosChatGptProcessIds() async {
    final result = await Process.run('/bin/ps', ['-axo', 'pid=,command=']);
    if (result.exitCode != 0) {
      await _restartDiagnostics.record('process_list_failed', {
        'exit_code': result.exitCode,
      });
      return const [];
    }
    return result.stdout
        .toString()
        .split('\n')
        .map(RegExp(r'^\s*(\d+)\s+(.+)$').firstMatch)
        .whereType<RegExpMatch>()
        .where(
          (match) => _macosChatGptProcessPattern.hasMatch(match.group(2)!),
        )
        .map((match) => int.parse(match.group(1)!))
        .toList(growable: false);
  }

  Future<bool> _scheduleMacosChatGptRestart({bool withCdp = false}) async {
    final processIds = await _macosChatGptProcessIds();
    final toolbarAppPath = _currentMacosAppPath();
    try {
      await Process.start(
        '/bin/sh',
        [
          '-c',
          '''
log_path="\$1"
toolbar_pid="\$2"
toolbar_app="\$3"
shift 3
cdp_enabled="\$1"
shift 1
log_event() {
  printf '{"timestamp":"%s","event":"%s"}\\n' "\$(/bin/date -u +%Y-%m-%dT%H:%M:%SZ)" "\$1" >> "\$log_path"
}
log_event helper_started
for pid in "\$@"; do
  /bin/kill -KILL "\$pid" 2>/dev/null || true
done
for attempt in \$(/usr/bin/seq 1 50); do
  alive=0
  for pid in "\$@"; do
    if /bin/kill -0 "\$pid" 2>/dev/null; then alive=1; fi
  done
  if [ "\$alive" -eq 0 ]; then break; fi
  /bin/sleep 0.1
done
if [ "\$cdp_enabled" = "1" ]; then
  /usr/bin/open -n -b com.openai.codex --args --remote-debugging-port=9222
else
  /usr/bin/open -n -b com.openai.codex
fi
if [ "\$?" -eq 0 ]; then
  log_event helper_launch_succeeded
else
  log_event helper_primary_launch_failed
  if [ "\$cdp_enabled" = "1" ]; then
    /usr/bin/open -n /Applications/Codex.app --args --remote-debugging-port=9222
  else
    /usr/bin/open -n /Applications/Codex.app
  fi
  if [ "\$?" -eq 0 ]; then
    log_event helper_fallback_launch_succeeded
  else
    log_event helper_launch_failed
  fi
fi
/bin/sleep 1
if ! /bin/kill -0 "\$toolbar_pid" 2>/dev/null && [ -n "\$toolbar_app" ]; then
  if /usr/bin/open -n "\$toolbar_app"; then
    log_event helper_toolbar_launch_succeeded
  else
    log_event helper_toolbar_launch_failed
  fi
else
  log_event helper_toolbar_retained
fi
''',
          'follow-codex-restart-helper',
          _restartDiagnostics.logPath,
          '$pid',
          toolbarAppPath,
          withCdp ? '1' : '0',
          ...processIds.map((processId) => '$processId'),
        ],
        mode: ProcessStartMode.detached,
      );
      await _restartDiagnostics.record('restart_helper_scheduled', {
        'process_ids': processIds,
        'cdp_enabled': withCdp,
      });
      return true;
    } catch (error) {
      await _restartDiagnostics.record('restart_helper_schedule_failed', {
        'error': error.toString(),
      });
      return false;
    }
  }

  String _currentMacosAppPath() {
    const marker = '/Contents/MacOS/';
    final executable = Platform.resolvedExecutable;
    final markerIndex = executable.indexOf(marker);
    if (markerIndex <= 0) {
      return '';
    }
    return executable.substring(0, markerIndex);
  }

  Future<void> _toggleGatewayLogs() async {
    if (_logsVisible) {
      _logRefreshTimer?.cancel();
      _logRefreshTimer = null;
      setState(() {
        _logsVisible = false;
      });
      return;
    }

    await widget.gatewayLogReader.clear();
    final text = await widget.gatewayLogReader.readLatest();
    if (!mounted) {
      return;
    }
    _companyAccountRefreshTimer?.cancel();
    _companyAccountRefreshTimer = null;
    setState(() {
      _gatewayLogText = text;
      _logsVisible = true;
      _providerStatusVisible = false;
      _petAnimationMenuVisible = false;
      _testToolsMenuVisible = false;
      _chatSkinMenuVisible = false;
      _modelMenuProvider = null;
      _companyAccountsVisible = false;
    });
    _logRefreshTimer?.cancel();
    _logRefreshTimer = Timer.periodic(
      const Duration(milliseconds: 600),
      (_) => unawaited(_refreshGatewayLogs()),
    );
  }

  Future<void> _refreshGatewayLogs() async {
    if (!_logsVisible) {
      return;
    }
    final text = await widget.gatewayLogReader.readLatest();
    if (!mounted || !_logsVisible) {
      return;
    }
    setState(() {
      _gatewayLogText = text;
    });
  }

  void _hideModelMenu() {
    if (!mounted || _modelMenuProvider == null) {
      return;
    }
    setState(() {
      _modelMenuProvider = null;
    });
  }

  void _hideCompanyAccounts() {
    if (!mounted || !_companyAccountsVisible) {
      return;
    }
    _companyAccountRefreshTimer?.cancel();
    _companyAccountRefreshTimer = null;
    setState(() {
      _companyAccountsVisible = false;
    });
  }

  bool _tryOpenProviderDialog(String key) {
    if (_openProviderDialogKeys.contains(key)) {
      return false;
    }
    _openProviderDialogKeys.add(key);
    return true;
  }

  void _closeProviderDialog(String key) {
    _openProviderDialogKeys.remove(key);
  }

  Future<void> _followCodexWindow() async {
    if ((!Platform.isWindows && !Platform.isMacOS) || _followInProgress) {
      return;
    }
    _followInProgress = true;
    try {
      _toolbarWindow ??= await _anchor.findCurrentProcessWindow();
      final toolbarWindow = _toolbarWindow;
      final attachedCodexWindow = _attachedCodexWindow;
      if (attachedCodexWindow != null &&
          !_exiting &&
          !_restartingCodex &&
          !await _anchor.isWindowAlive(attachedCodexWindow)) {
        await _handleCodexClosed();
        return;
      }
      if (_hiddenToStatusItem) {
        return;
      }

      final hwnd = await _anchor.findCodexWindow();
      if (!await _anchor.isUsableTargetWindow(hwnd)) {
        _resetCodexWindowCandidate();
        if (_petHuntVisible) {
          await _hidePetHunt();
        }
        await _maybeRequestMacosScreenCaptureAccess();
        if (!_restartingCodex && toolbarWindow != null && _toolbarVisible) {
          await _anchor.hideWindow(toolbarWindow);
          _toolbarVisible = false;
        }
        if (_hasAttachedCodexWindow &&
            !_exiting &&
            !_restartingCodex &&
            !await _anchor.hasAnyCodexWindow()) {
          await _handleCodexClosed();
        }
        return;
      }

      final bounds = await _anchor.boundsForWindow(hwnd!);
      if (bounds == null) {
        _resetCodexWindowCandidate();
        return;
      }

      if (!_toolbarVisible && !_isStableCodexWindow(hwnd)) {
        return;
      }

      if (_restartingCodex) {
        _restartingCodex = false;
      }

      final placement = _anchor.placementForBounds(
        bounds,
        toolbarHeight: _toolbarHeight,
      );
      if (toolbarWindow != null) {
        _restartingCodex = false;
        _hasAttachedCodexWindow = true;
        _attachedCodexWindow = hwnd;
        await _anchor.moveWindow(toolbarWindow, placement, afterWindow: hwnd);
        if (!_toolbarVisible) {
          await _anchor.showWindow(toolbarWindow);
          _toolbarVisible = true;
        }
        await _refreshPetPlacement();
      }
    } finally {
      _followInProgress = false;
    }
  }

  bool _isStableCodexWindow(int hwnd) {
    if (_candidateCodexWindow != hwnd) {
      _candidateCodexWindow = hwnd;
      _candidateCodexWindowPolls = 1;
      return false;
    }
    _candidateCodexWindowPolls += 1;
    return _candidateCodexWindowPolls >= _codexWindowStablePolls;
  }

  void _resetCodexWindowCandidate() {
    _candidateCodexWindow = null;
    _candidateCodexWindowPolls = 0;
  }

  Future<void> _maybeRequestMacosScreenCaptureAccess() async {
    if (!Platform.isMacOS || _macosScreenCapturePrompted || _exiting) {
      return;
    }
    if (!await _anchor.hasAnyCodexProcess()) {
      return;
    }
    if (await _anchor.hasMacosScreenCaptureAccess()) {
      return;
    }
    _macosScreenCapturePrompted = true;
    _showFeedback('未授权屏幕录制，工具栏暂时无法贴靠 ChatGPT');
  }

  Future<void> _toggleHosts() async {
    _hideModelMenu();
    _hideCompanyAccounts();
    try {
      final result = await _hostsToggler.toggle();
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.copyWith(hostsEnabled: result.enabled);
        _hostsTooltip = result.enabled ? 'Hosts off' : 'Hosts on';
      });
      _showFeedback(result.message);
      unawaited(
        _feedbackDialog.show(
          title: result.enabled ? 'Hosts enabled' : 'Hosts disabled',
          message: result.message,
          isError: !result.verified,
          themeMode: _themeMode,
          context: context,
        ),
      );
    } catch (error) {
      stderr.writeln('Failed to edit hosts: $error');
      if (!mounted) {
        return;
      }
      final message = _hostsErrorTooltip(error);
      setState(() {
        _hostsTooltip = message;
      });
      _showFeedback(message);
      unawaited(
        _feedbackDialog.show(
          title: 'Hosts failed',
          message: '$message\n$error',
          isError: true,
          themeMode: _themeMode,
          context: context,
        ),
      );
    }
  }

  Future<void> _syncProviderAutoSyncState() async {
    try {
      final enabled = await _providerSyncSettingsStore.readEnabled();
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState =
            _toolbarState.copyWith(providerAutoSyncEnabled: enabled);
      });
    } catch (error) {
      stderr.writeln('Failed to read provider sync setting: $error');
    }
  }

  Future<void> _restoreToolbarSelection() async {
    try {
      final selection = await _toolbarSelectionStore.read();
      if (selection == null || !mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.copyWith(activeSelection: selection);
      });
    } catch (error) {
      stderr.writeln('Failed to read toolbar selection: $error');
    }
  }

  Future<void> _rememberToolbarSelection(ActiveSelection selection) async {
    try {
      await _toolbarSelectionStore.write(selection);
    } catch (error) {
      stderr.writeln('Failed to save toolbar selection: $error');
    }
  }

  Future<void> _toggleProviderAutoSync() async {
    _hideModelMenu();
    final enabled = !_toolbarState.providerAutoSyncEnabled;
    try {
      await _providerSyncSettingsStore.writeEnabled(enabled);
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState =
            _toolbarState.copyWith(providerAutoSyncEnabled: enabled);
      });
      _showFeedback(
          enabled ? 'Provider auto sync on.' : 'Provider auto sync off.');
    } catch (error) {
      stderr.writeln('Failed to update provider sync setting: $error');
      _showFeedback('Sync setting failed');
    }
  }

  Future<void> _restorePetAnimationState() async {
    try {
      final enabled = await _petAnimationSettingsStore.readEnabled();
      if (!mounted) return;
      setState(() => _petAnimationEnabled = enabled);
      if (enabled) _startPetTurnMonitoring();
    } catch (error) {
      stderr.writeln('Failed to restore pet animation setting: $error');
    }
  }

  Future<void> _restorePetAnimationMode() async {
    try {
      final mode = await _petAnimationModeStore.read();
      if (!mounted) return;
      setState(() => _petAnimationMode = mode);
    } catch (error) {
      stderr.writeln('Failed to restore pet animation mode: $error');
    }
  }

  void _togglePetAnimationMenu() {
    _hideModelMenu();
    _hideCompanyAccounts();
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = false;
      _testToolsMenuVisible = false;
      _chatSkinMenuVisible = false;
      _petAnimationMenuVisible = !_petAnimationMenuVisible;
    });
  }

  void _toggleTestToolsMenu() {
    _hideModelMenu();
    _hideCompanyAccounts();
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = false;
      _petAnimationMenuVisible = false;
      _chatSkinMenuVisible = false;
      _testToolsMenuVisible = !_testToolsMenuVisible;
    });
  }

  void _toggleChatSkinMenu() {
    _hideModelMenu();
    _hideCompanyAccounts();
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = false;
      _petAnimationMenuVisible = false;
      _testToolsMenuVisible = false;
      _chatSkinMenuVisible = !_chatSkinMenuVisible;
    });
    if (_chatSkinMenuVisible) unawaited(_loadChatSkinPackages());
  }

  Future<void> _syncStatusItemMenu() async {
    await _anchor.updateStatusItemMenu(
      showModelActions: widget.showModelButtons,
      skinPackages: _chatSkinPackages
          .map((package) => {
                'id': package.id,
                'name': package.name,
                'swatchColor': package.swatchColor,
              })
          .toList(growable: false),
      selectedSkinId: _toolbarState.chatSkinId,
      chatSkinApplied: _toolbarState.chatSkinApplied,
    );
  }

  Future<void> _loadChatSkinPackages() async {
    try {
      final packages = await _chatSkinPackageCatalog.load();
      if (!mounted) return;
      final savedId = await _chatSkinSelectionStore.read();
      final selected = savedId == null
          ? null
          : packages.where((package) => package.id == savedId).firstOrNull;
      final removedSelectedPackage =
          savedId != null && selected == null && _toolbarState.chatSkinApplied;
      if (removedSelectedPackage) {
        await _chatSkinController.restore();
        await _chatSkinSelectionStore.clear();
      }
      setState(() {
        _chatSkinPackages = packages;
        _toolbarState = _toolbarState
            .selectChatSkinId(selected?.id ?? '')
            .setChatSkinApplied(
                selected != null && _toolbarState.chatSkinApplied);
      });
      await _syncStatusItemMenu();
    } catch (error) {
      stderr.writeln('Failed to load skin packages: $error');
    }
  }

  ChatSkinPackage? get _selectedChatSkinPackage {
    for (final package in _chatSkinPackages) {
      if (package.id == _toolbarState.chatSkinId) return package;
    }
    return null;
  }

  Future<void> _applyChatSkinPackage(ChatSkinPackage package) async {
    await _applySkinWithTheme(
      await package.preferredCodexTheme(),
      () => _chatSkinController.applyPackage(package),
    );
  }

  Future<void> _applySkinWithTheme(
    CodexThemeMode? themeMode,
    Future<void> Function() applySkin,
  ) async {
    if (themeMode != null) {
      await _writeCodexThemeForSkin(themeMode);
    }
    try {
      await _applyLiveThemeAndSkin(themeMode, applySkin);
      return;
    } on CodexChatSkinException catch (error) {
      if (!error.endpointUnavailable ||
          !Platform.isMacOS ||
          widget.startCodex != null) {
        rethrow;
      }
      throw const CodexChatSkinException(
        '当前 Codex 未开启皮肤注入端口，本次不自动重启 Codex',
        endpointUnavailable: true,
      );
    }
  }

  Future<void> _applyLiveThemeAndSkin(
    CodexThemeMode? themeMode,
    Future<void> Function() applySkin,
  ) async {
    if (themeMode != null) {
      await _chatSkinController.applyTheme(themeMode);
    }
    await applySkin();
  }

  Future<void> _writeCodexThemeForSkin(CodexThemeMode themeMode) async {
    try {
      await _themeReader.write(themeMode);
    } on FileSystemException catch (error) {
      throw CodexChatSkinException(
        'Codex 主题配置写入失败：${error.message}',
      );
    }
  }

  Future<void> _restartCodexForChatSkin() async {
    if (_restartingCodex) {
      throw const CodexChatSkinException('Codex 正在重启，请稍候');
    }
    _restartingCodex = true;
    try {
      _showFeedback('正在重启 Codex 以应用皮肤…');
      await _hideToolbarForRestart();
      final scheduled = await _scheduleMacosChatGptRestart(withCdp: true);
      if (!scheduled) {
        throw const CodexChatSkinException('Codex 未能以 CDP 模式启动');
      }
      await _chatSkinController.waitForEndpoint();
      if (!await _waitForCodexWindowStart()) {
        throw const CodexChatSkinException('Codex 窗口未能在 CDP 启动后出现');
      }
    } finally {
      _restartingCodex = false;
    }
  }

  Future<void> _toggleChatSkin() async {
    _hideModelMenu();
    _hideCompanyAccounts();
    final shouldApply = !_toolbarState.chatSkinApplied;
    try {
      if (shouldApply) {
        final package = _selectedChatSkinPackage;
        if (package == null) {
          throw const CodexChatSkinException('未找到已选择的皮肤目录');
        }
        await _applyChatSkinPackage(package);
      } else {
        await _chatSkinController.restore();
      }
      if (!mounted) return;
      setState(() {
        _toolbarState = _toolbarState.setChatSkinApplied(shouldApply);
        _chatSkinMenuVisible = false;
      });
      await _syncStatusItemMenu();
      _showFeedback(
        shouldApply
            ? '${_selectedChatSkinPackage!.name} 已应用'
            : '已恢复 Codex 默认皮肤',
      );
    } on CodexChatSkinException catch (error) {
      _showFeedback(error.message);
    } catch (error) {
      stderr.writeln('Failed to toggle Codex chat skin: $error');
      _showFeedback('皮肤操作失败');
    }
  }

  Future<void> _applyTestToolbarMenu() async {
    _hideModelMenu();
    _hideCompanyAccounts();
    if (mounted) {
      setState(() {
        _logsVisible = false;
        _providerStatusVisible = false;
        _petAnimationMenuVisible = false;
        _chatSkinMenuVisible = false;
        _testToolsMenuVisible = false;
      });
    }
    try {
      await _applySkinWithTheme(
        null,
        () => _chatSkinController.apply(ChatSkin.skin3),
      );
      _showFeedback('顶部工具栏测试菜单已加载');
    } on CodexChatSkinException catch (error) {
      _showFeedback(error.message);
    } catch (error) {
      stderr.writeln('Failed to load test toolbar menu: $error');
      _showFeedback('测试菜单加载失败');
    }
  }

  Future<void> _selectChatSkinPackage(ChatSkinPackage package) async {
    final keepApplied =
        _toolbarState.chatSkinApplied && _toolbarState.chatSkinId == package.id;
    if (mounted) {
      setState(() {
        _toolbarState = _toolbarState
            .selectChatSkinId(package.id)
            .setChatSkinApplied(keepApplied);
      });
    }
    await _chatSkinSelectionStore.write(package.id);
    await _syncStatusItemMenu();
    try {
      await _applyChatSkinPackage(package);
      if (!mounted) return;
      setState(() {
        _toolbarState = _toolbarState.setChatSkinApplied(true);
        _chatSkinMenuVisible = false;
      });
      await _syncStatusItemMenu();
      _showFeedback('${package.name} 已应用');
    } on CodexChatSkinException catch (error) {
      _showFeedback(error.message);
    } catch (error) {
      stderr.writeln('Failed to select skin package: $error');
      _showFeedback('皮肤操作失败');
    }
  }

  Future<void> _selectChatSkinPackageById(String skinId) async {
    var package = _chatSkinPackageById(skinId);
    if (package == null) {
      await _loadChatSkinPackages();
      package = _chatSkinPackageById(skinId);
    }
    if (package == null) {
      _showFeedback('未找到皮肤包');
      return;
    }
    await _selectChatSkinPackage(package);
  }

  ChatSkinPackage? _chatSkinPackageById(String skinId) {
    for (final package in _chatSkinPackages) {
      if (package.id == skinId) {
        return package;
      }
    }
    return null;
  }

  Future<void> _restoreDefaultChatSkin() async {
    try {
      await _chatSkinController.restore();
      if (!mounted) return;
      setState(() {
        _toolbarState = _toolbarState.setChatSkinApplied(false);
        _chatSkinMenuVisible = false;
      });
      await _syncStatusItemMenu();
      _showFeedback('已恢复 Codex 默认皮肤');
    } on CodexChatSkinException catch (error) {
      _showFeedback(error.message);
    } catch (error) {
      stderr.writeln('Failed to restore Codex chat skin: $error');
      _showFeedback('皮肤恢复失败');
    }
  }

  Future<void> _selectPetAnimationMode(PetAnimationMode mode) async {
    if (!mode.isAvailable) return;
    try {
      await _petAnimationModeStore.write(mode);
      if (!mounted) return;
      setState(() {
        _petAnimationMode = mode;
        _petAnimationMenuVisible = false;
      });
    } catch (error) {
      stderr.writeln('Failed to select pet animation mode: $error');
      _showFeedback('Pet animation mode failed');
    }
  }

  Future<void> _togglePetAnimation() async {
    final enabled = !_petAnimationEnabled;
    if (_petAnimationMenuVisible) {
      setState(() => _petAnimationMenuVisible = false);
    }
    try {
      await _petAnimationSettingsStore.writeEnabled(enabled);
      if (!mounted) return;
      setState(() => _petAnimationEnabled = enabled);
      if (enabled) {
        _petTurnMonitor.reset();
        _startPetTurnMonitoring();
        await _pollPetTurn();
      } else {
        await _stopPetHunt();
      }
    } catch (error) {
      stderr.writeln('Failed to update pet animation setting: $error');
      _showFeedback('Pet setting failed');
    }
  }

  void _startPetTurnMonitoring() {
    _petTurnTimer ??= Timer.periodic(
      const Duration(milliseconds: 700),
      (_) => unawaited(_pollPetTurn()),
    );
  }

  Future<void> _pollPetTurn() async {
    if (!_petAnimationEnabled) return;
    final hasCodexProcess = await _anchor.hasAnyCodexProcess();
    if (!hasCodexProcess) {
      _petTurnMonitor.reset();
      _petTaskInProgress = false;
      await _hidePetHunt();
      return;
    }
    final signal = await _petTurnMonitor.poll();
    if (signal == CodexTurnSignal.started) {
      _petTaskInProgress = true;
      try {
        if (_petAnimationMode == PetAnimationMode.catFishing) {
          final target = await _fishingTarget();
          if (target == null) return;
          await _petOverlayController.startFishing(target);
        } else if (_petAnimationMode == PetAnimationMode.catPeeking) {
          final target = await _peekingTarget();
          if (target == null) return;
          await _petOverlayController.startPeeking(target);
        } else {
          await _petOverlayController.startHunt();
        }
        _petHuntVisible = true;
      } catch (error) {
        stderr.writeln('Failed to start pet overlay: $error');
      }
    } else if (signal == CodexTurnSignal.completed && _petHuntVisible) {
      _petTaskInProgress = false;
      await _petOverlayController.finishHunt();
      _petHuntVisible = false;
    } else if (signal == CodexTurnSignal.completed) {
      _petTaskInProgress = false;
    }
  }

  Future<void> _refreshFishingPlacement() async {
    if (!_petTaskInProgress ||
        _petAnimationMode != PetAnimationMode.catFishing) {
      return;
    }
    final target = await _fishingTarget();
    if (target == null) return;
    if (_petHuntVisible) {
      await _petOverlayController.updateFishing(target);
      return;
    }
    await _petOverlayController.startFishing(target);
    _petHuntVisible = true;
  }

  Future<void> _refreshPetPlacement() async {
    switch (_petAnimationMode) {
      case PetAnimationMode.catFishing:
        await _refreshFishingPlacement();
      case PetAnimationMode.catPeeking:
        await _refreshPeekingPlacement();
      case PetAnimationMode.catChasesMouse:
        return;
    }
  }

  Future<void> _refreshPeekingPlacement() async {
    if (!_petTaskInProgress ||
        _petAnimationMode != PetAnimationMode.catPeeking) {
      return;
    }
    final target = await _peekingTarget();
    if (target == null) return;
    if (_petHuntVisible) {
      await _petOverlayController.updatePeeking(target);
      return;
    }
    await _petOverlayController.startPeeking(target);
    _petHuntVisible = true;
  }

  Future<Map<String, double>?> _fishingTarget() async {
    final codexWindow = _attachedCodexWindow;
    final toolbarWindow = _toolbarWindow;
    if (codexWindow == null || toolbarWindow == null) return null;
    final codexBounds = await _anchor.boundsForWindow(codexWindow);
    final toolbarBounds = await _anchor.boundsForWindow(toolbarWindow);
    if (codexBounds == null || toolbarBounds == null) return null;
    final toolbarHeight = ToolbarMetrics.heightForItemCount(
      widget.showModelButtons
          ? ToolbarMetrics.itemCount + 3
          : ToolbarMetrics.itemCount,
    );
    return {
      'toolbarLeft': toolbarBounds.left.toDouble(),
      'toolbarTop': toolbarBounds.top.toDouble(),
      'toolbarRight': toolbarBounds.left + ToolbarMetrics.width,
      'toolbarBottom': toolbarBounds.top + toolbarHeight,
      'targetX': codexBounds.left + codexBounds.width / 2,
      'targetY': codexBounds.top + codexBounds.height / 2,
    };
  }

  Future<Map<String, double>?> _peekingTarget() async {
    final codexWindow = _attachedCodexWindow;
    if (codexWindow == null) return null;
    final codexBounds = await _anchor.boundsForWindow(codexWindow);
    if (codexBounds == null) return null;
    return {
      'targetLeft': codexBounds.left.toDouble(),
      'targetTop': codexBounds.top.toDouble(),
      'targetRight': codexBounds.right.toDouble(),
      'targetBottom': codexBounds.bottom.toDouble(),
    };
  }

  Future<void> _stopPetHunt() async {
    _petTurnTimer?.cancel();
    _petTurnTimer = null;
    _petTurnMonitor.reset();
    _petTaskInProgress = false;
    await _hidePetHunt();
  }

  Future<void> _hidePetHunt() async {
    _petHuntVisible = false;
    await _petOverlayController.hide();
  }

  Future<void> _toggleProviderStatusPanel() async {
    if (_providerStatusVisible) {
      setState(() {
        _providerStatusVisible = false;
        _providerStatusLoading = false;
      });
      return;
    }

    _hideModelMenu();
    _hideCompanyAccounts();
    _logRefreshTimer?.cancel();
    _logRefreshTimer = null;
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = true;
      _providerStatusLoading = true;
      _petAnimationMenuVisible = false;
      _testToolsMenuVisible = false;
      _chatSkinMenuVisible = false;
    });

    try {
      final result = await _providerSyncRunner.status();
      final status = CodexProviderStatus.parse(
        result.displayText,
        error: result.success ? null : 'ChatGPT provider status failed',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _providerStatus = status;
        _providerStatusLoading = false;
      });
    } catch (error) {
      stderr.writeln('Failed to read provider status: $error');
      if (!mounted) {
        return;
      }
      setState(() {
        _providerStatus = CodexProviderStatus.parse(
          '',
          error: error.toString(),
        );
        _providerStatusLoading = false;
      });
    }
  }

  Future<void> _syncProfileState() async {
    try {
      final profile = await _profileRepository.readProfile();
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.selectProfile(profile);
      });
    } catch (error) {
      stderr.writeln('Failed to read profile config: $error');
    }
  }

  Future<void> _restoreStartupSelectionState() async {
    await _syncProfileState();
    await _restoreToolbarSelection();
    await _restoreActiveModelGateway();
  }

  Future<void> _syncHostsState() async {
    try {
      final enabled = await _hostsToggler.readEnabled();
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.copyWith(hostsEnabled: enabled);
        _hostsTooltip = enabled ? 'Hosts off' : 'Hosts on';
      });
    } catch (error) {
      stderr.writeln('Failed to read hosts: $error');
      if (!mounted) {
        return;
      }
      setState(() {
        _hostsTooltip = 'Hosts unreadable';
      });
    }
  }

  Future<void> _restoreActiveModelGateway() async {
    try {
      final provider = await _profileRepository.readActiveModelGateway();
      if (provider == null) {
        return;
      }
      final settings = await _modelGatewaySettingsStore.read(provider);
      _statusServer.settings = settings;
      final serverResult = await _statusServer.start();
      if (!serverResult.running || serverResult.port == null) {
        if (mounted) {
          setState(() {
            _serviceStatus = const ToolbarServiceStatus.failed();
          });
          _showFeedback('${_modelFeedbackLabel(provider)} gateway failed');
        }
        return;
      }
      await _profileRepository.applyModelGateway(
        settings,
        gatewayBaseUrl: 'http://127.0.0.1:${serverResult.port}/v1',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.selectModel(provider);
        _serviceStatus = ToolbarServiceStatus.running(port: serverResult.port!);
        _selectedGatewayModel = settings.selectedModel;
      });
      _showFeedback('${_modelFeedbackLabel(provider)} gateway restored.');
    } catch (error) {
      stderr.writeln('Failed to restore model gateway: $error');
    }
  }

  Future<void> _selectProfile(ActiveProfile profile) async {
    _hideModelMenu();
    _hideCompanyAccounts();
    if (profile == ActiveProfile.personal) {
      await _stopModelGateway();
      await _applyPersonalProfile();
      return;
    }
    await _applyCompanyProfile();
  }

  Future<void> _applyPersonalProfile() async {
    try {
      await _restartCodexAfterApply(() async {
        await _profileRepository.applyPersonal();
        if (!mounted) {
          return;
        }
        setState(() {
          _toolbarState = _toolbarState.selectProfile(ActiveProfile.personal);
        });
        unawaited(_rememberToolbarSelection(_toolbarState.activeSelection));
        _showFeedback('Personal config applied.');
      });
    } catch (error) {
      stderr.writeln('Failed to apply personal config: $error');
      _showFeedback('Personal failed');
    }
  }

  Future<void> _applyCompanyProfile() async {
    const dialogKey = 'company-provider';
    if (!_tryOpenProviderDialog(dialogKey)) {
      return;
    }
    try {
      final current = widget.companyEndpointSettings ??
          await _profileRepository.readCompanySettings();
      if (!mounted) {
        return;
      }
      final settings = await _companyProviderDialog.show(
        initialSettings: current,
        themeMode: _themeMode,
        context: context,
      );
      if (settings == null) {
        return;
      }
      await _stopModelGateway();
      await _restartCodexAfterApply(() async {
        await _profileRepository.applyCompany(settings);
        if (!mounted) {
          return;
        }
        setState(() {
          _toolbarState = _toolbarState.selectProfile(ActiveProfile.company);
        });
        unawaited(_rememberToolbarSelection(_toolbarState.activeSelection));
        _showFeedback('Company config applied.');
      });
    } catch (error) {
      stderr.writeln('Failed to apply company config: $error');
      _showFeedback('Company failed');
    } finally {
      _closeProviderDialog(dialogKey);
    }
  }

  Future<void> _stopModelGateway() async {
    await _statusServer.stop();
    if (!mounted) {
      return;
    }
    setState(() {
      _serviceStatus = const ToolbarServiceStatus.failed();
    });
  }

  Future<void> _applyDeepSeekProfile() async {
    await _applyModelGatewayProfile(
      ActiveModel.deepSeek,
      providerLabel: 'DEEPSEEK',
      title: 'DeepSeek provider',
      subtitle: 'Edit ChatGPT DeepSeek endpoint',
      feedbackLabel: 'DeepSeek',
    );
  }

  Future<void> _applyGlmProfile() async {
    await _applyModelGatewayProfile(
      ActiveModel.glm,
      providerLabel: 'GLM',
      title: 'GLM provider',
      subtitle: 'Edit ChatGPT Zhipu GLM endpoint',
      feedbackLabel: 'GLM',
    );
  }

  Future<void> _applyQwenProfile() async {
    await _applyModelGatewayProfile(
      ActiveModel.qwen,
      providerLabel: 'QWEN',
      title: 'Qwen provider',
      subtitle: 'Edit ChatGPT Qwen endpoint',
      feedbackLabel: 'Qwen',
    );
  }

  Future<void> _applyModelGatewayProfile(
    ActiveModel provider, {
    required String providerLabel,
    required String title,
    required String subtitle,
    required String feedbackLabel,
  }) async {
    final dialogKey = 'model-provider-${provider.name}';
    if (!_tryOpenProviderDialog(dialogKey)) {
      return;
    }
    _hideModelMenu();
    _hideCompanyAccounts();
    try {
      final current = await _modelGatewaySettingsStore.read(provider);
      if (!mounted) {
        return;
      }
      final settings = await _companyProviderDialog.show(
        initialSettings: CompanyProviderSettings(
          baseUrl: current.baseUrl,
          bearerToken: current.bearerToken,
        ),
        themeMode: _themeMode,
        context: context,
        providerLabel: providerLabel,
        title: title,
        subtitle: subtitle,
      );
      if (settings == null) {
        return;
      }
      final gatewaySettings = current.copyWith(
        baseUrl: settings.baseUrl,
        bearerToken: settings.bearerToken,
      );
      await _stopModelGateway();
      await _restartCodexAfterApply(() async {
        await _modelGatewaySettingsStore.write(gatewaySettings);
        _statusServer.settings = gatewaySettings;
        final serverResult = await _statusServer.start();
        if (!serverResult.running || serverResult.port == null) {
          throw Exception(
            'Failed to start $feedbackLabel gateway: ${serverResult.error}',
          );
        }
        await _profileRepository.applyModelGateway(
          gatewaySettings,
          gatewayBaseUrl: 'http://127.0.0.1:${serverResult.port}/v1',
        );
        if (!mounted) {
          return;
        }
        setState(() {
          _toolbarState = _toolbarState.selectModel(provider);
          _serviceStatus =
              ToolbarServiceStatus.running(port: serverResult.port!);
          _selectedGatewayModel = gatewaySettings.selectedModel;
        });
        unawaited(_rememberToolbarSelection(_toolbarState.activeSelection));
        _showFeedback('$feedbackLabel gateway ready.');
      });
    } catch (error) {
      stderr.writeln('Failed to apply $feedbackLabel config: $error');
      _showFeedback('$feedbackLabel failed');
    } finally {
      _closeProviderDialog(dialogKey);
    }
  }

  Future<void> _selectGatewayModel(ActiveModel provider, String model) async {
    try {
      final current = await _modelGatewaySettingsStore.read(provider);
      final gatewaySettings = current.copyWith(model: model);
      await _modelGatewaySettingsStore.write(gatewaySettings);
      _statusServer.settings = gatewaySettings;
      final serverResult = await _statusServer.start();
      if (!serverResult.running || serverResult.port == null) {
        if (!mounted) {
          return;
        }
        setState(() {
          _modelMenuProvider = null;
          _serviceStatus = const ToolbarServiceStatus.failed();
        });
        _showFeedback('${_modelFeedbackLabel(provider)} gateway failed');
        return;
      }
      await _profileRepository.applyModelGateway(
        gatewaySettings,
        gatewayBaseUrl: 'http://127.0.0.1:${serverResult.port}/v1',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelMenuProvider = null;
        _toolbarState = _toolbarState.selectModel(provider);
        _serviceStatus = ToolbarServiceStatus.running(port: serverResult.port!);
        _selectedGatewayModel = gatewaySettings.selectedModel;
      });
      unawaited(_rememberToolbarSelection(_toolbarState.activeSelection));
    } catch (error) {
      stderr.writeln('Failed to select model $model: $error');
      _showFeedback('Model failed');
    }
  }

  Future<void> _toggleModelMenu(ActiveModel provider) async {
    _hideCompanyAccounts();
    final selected = _modelMenuProvider == provider
        ? _selectedGatewayModel
        : (await _modelGatewaySettingsStore.read(provider)).selectedModel;
    final models = await _modelGatewaySettingsStore.modelsFor(provider);
    if (!mounted) {
      return;
    }
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = false;
      _logRefreshTimer?.cancel();
      _logRefreshTimer = null;
      _modelMenuProvider = _modelMenuProvider == provider ? null : provider;
      _selectedGatewayModel = selected;
      _modelMenuModels = models;
    });
  }

  Future<void> _toggleCompanyAccounts() async {
    _hideModelMenu();
    _logRefreshTimer?.cancel();
    _logRefreshTimer = null;
    if (_companyAccountsVisible) {
      _companyAccountRefreshTimer?.cancel();
      _companyAccountRefreshTimer = null;
      setState(() {
        _companyAccountsVisible = false;
      });
      return;
    }

    final session = await _companyAccountStore.read();
    if (!mounted) {
      return;
    }
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = false;
      _companyAccountsVisible = true;
      _companyAccountSession = session;
      _companyAccountMessage = null;
    });
    if (session.hasLogin) {
      await _refreshCompanyAccounts();
      _startCompanyAccountRefreshTimer();
    }
  }

  void _startCompanyAccountRefreshTimer() {
    _companyAccountRefreshTimer?.cancel();
    _companyAccountRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_refreshCompanyAccounts()),
    );
  }

  Future<CompanyProviderSettings> _readCompanyEndpointSettings() async {
    if (widget.companyEndpointSettings != null) {
      return widget.companyEndpointSettings!;
    }
    final settings = await _profileRepository.readCompanySettings();
    if (settings.baseUrl.trim().isEmpty) {
      return CompanyProviderSettings.defaults;
    }
    return settings;
  }

  Future<void> _refreshCompanyAccounts() async {
    setState(() {
      _companyAccountsLoading = true;
      _companyAccountMessage = null;
    });
    try {
      final result = await _companyAccountClient.fetchAccounts(
        settings: await _readCompanyEndpointSettings(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _companyAccountsLoading = false;
        _companyAccountSession = result.session;
        _companyAccounts = result.accounts;
        _companyUsageRanking = result.usageRanking;
        _companyAccountMessage =
            result.session.hasLogin ? null : 'Login required';
      });
    } catch (error) {
      final session = await _companyAccountStore.read();
      if (!mounted) {
        return;
      }
      setState(() {
        _companyAccountsLoading = false;
        _companyAccountSession = session;
        if (!session.hasLogin) {
          _companyAccounts = const [];
          _companyUsageRanking = const [];
        }
        _companyAccountMessage = error.toString();
      });
    }
  }

  Future<void> _loginCompanyAccount(String email, String password) async {
    setState(() {
      _companyAccountsLoading = true;
      _companyAccountMessage = null;
    });
    try {
      final result = await _companyAccountClient.loginAndFetchAccounts(
        settings: await _readCompanyEndpointSettings(),
        email: email,
        password: password,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _companyAccountsLoading = false;
        _companyAccountSession = result.session;
        _companyAccounts = result.accounts;
        _companyUsageRanking = result.usageRanking;
      });
      _startCompanyAccountRefreshTimer();
    } catch (error) {
      final session = await _companyAccountStore.read();
      if (!mounted) {
        return;
      }
      setState(() {
        _companyAccountsLoading = false;
        _companyAccountSession = session;
        if (!session.hasLogin) {
          _companyAccounts = const [];
          _companyUsageRanking = const [];
        }
        _companyAccountMessage = error.toString();
      });
    }
  }

  String _modelFeedbackLabel(ActiveModel provider) {
    return switch (provider) {
      ActiveModel.deepSeek => 'DeepSeek',
      ActiveModel.glm => 'GLM',
      ActiveModel.qwen => 'Qwen',
    };
  }

  void _showFeedback(String message) {
    _feedbackTimer?.cancel();
    if (!mounted) {
      return;
    }
    setState(() {
      _feedbackMessage = message;
    });
    _feedbackTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _feedbackMessage = null;
      });
    });
  }

  String _hostsErrorTooltip(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('access is denied') ||
        text.contains('permission denied') ||
        text.contains('拒绝访问')) {
      return 'Need admin';
    }
    return 'Hosts failed';
  }

  @override
  Widget build(BuildContext context) {
    final palette = ToolbarPalette.fromTheme(_themeMode);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Align(
        alignment: Alignment.topLeft,
        child: ToolbarBar(
          state: _toolbarState,
          palette: palette,
          onSelectPersonal: () => _selectProfile(ActiveProfile.personal),
          onSelectCompany: () => _selectProfile(ActiveProfile.company),
          onShowCompanyAccounts: () {
            unawaited(_toggleCompanyAccounts());
          },
          onSelectDeepSeek: _applyDeepSeekProfile,
          onShowDeepSeekModels: () {
            unawaited(_toggleModelMenu(ActiveModel.deepSeek));
          },
          onSelectGlm: _applyGlmProfile,
          onShowGlmModels: () {
            unawaited(_toggleModelMenu(ActiveModel.glm));
          },
          onSelectQwen: _applyQwenProfile,
          onShowQwenModels: () {
            unawaited(_toggleModelMenu(ActiveModel.qwen));
          },
          onSelectGatewayModel: _selectGatewayModel,
          onToggleHosts: _toggleHosts,
          onToggleProviderAutoSync: () {
            unawaited(_toggleProviderAutoSync());
          },
          onTogglePetAnimation: () {
            unawaited(_togglePetAnimation());
          },
          onShowPetAnimationMenu: _togglePetAnimationMenu,
          onSelectPetAnimationMode: (mode) {
            unawaited(_selectPetAnimationMode(mode));
          },
          onShowTestToolsMenu: _toggleTestToolsMenu,
          onApplyTestToolbarMenu: () {
            unawaited(_applyTestToolbarMenu());
          },
          onToggleChatSkin: _toggleChatSkinMenu,
          onShowChatSkinMenu: _toggleChatSkinMenu,
          skinPackages: _chatSkinPackages,
          onSelectChatSkinPackage: (package) {
            unawaited(_selectChatSkinPackage(package));
          },
          onRestoreDefaultChatSkin: () {
            unawaited(_restoreDefaultChatSkin());
          },
          onShowProviderStatus: () {
            unawaited(_toggleProviderStatusPanel());
          },
          onToggleLogs: () {
            unawaited(_toggleGatewayLogs());
          },
          onExit: () {
            unawaited(_exitToolbar());
          },
          hostsTooltip: _hostsTooltip,
          providerSyncTooltip: _toolbarState.providerAutoSyncEnabled
              ? 'Auto sync off'
              : 'Auto sync on',
          petAnimationEnabled: _petAnimationEnabled,
          petAnimationMenuVisible: _petAnimationMenuVisible,
          petAnimationMode: _petAnimationMode,
          testToolsMenuVisible: _testToolsMenuVisible,
          chatSkinMenuVisible: _chatSkinMenuVisible,
          feedbackMessage: _feedbackMessage,
          status: _serviceStatus,
          gatewayLogText: _gatewayLogText,
          logsVisible: _logsVisible,
          providerStatusVisible: _providerStatusVisible,
          providerStatusLoading: _providerStatusLoading,
          providerStatus: _providerStatus,
          showModelButtons: widget.showModelButtons,
          modelMenuProvider: _modelMenuProvider,
          modelMenuModels: _modelMenuModels,
          selectedGatewayModel: _selectedGatewayModel,
          companyAccountsVisible: _companyAccountsVisible,
          companyAccountSession: _companyAccountSession,
          companyAccounts: _companyAccounts,
          companyUsageRanking: _companyUsageRanking,
          companyAccountsLoading: _companyAccountsLoading,
          companyAccountMessage: _companyAccountMessage,
          onCompanyLogin: (email, password) {
            unawaited(_loginCompanyAccount(email, password));
          },
          onRefreshCompanyAccounts: () {
            unawaited(_refreshCompanyAccounts());
          },
        ),
      ),
    );
  }
}

abstract class LogReader {
  const LogReader();

  Future<String> readLatest();

  Future<void> clear();
}

class GatewayLogReader extends LogReader {
  const GatewayLogReader({
    this.path,
    this.maxLines = 240,
  });

  final String? path;
  final int maxLines;

  @override
  Future<String> readLatest() async {
    final file = File(path ?? ModelGatewayServer.defaultLogPath);
    if (!await file.exists()) {
      return 'No gateway log yet.\n${file.path}';
    }
    final lines = await file.readAsLines();
    if (lines.isEmpty) {
      return 'Gateway log is empty.\n${file.path}';
    }
    final start = lines.length > maxLines ? lines.length - maxLines : 0;
    return lines.sublist(start).join('\n');
  }

  @override
  Future<void> clear() async {
    final file = File(path ?? ModelGatewayServer.defaultLogPath);
    await file.parent.create(recursive: true);
    await file.writeAsString('');
  }
}

class ChatGptLogReader extends LogReader {
  const ChatGptLogReader({
    this.homePath,
    this.maxLines = 240,
    this.now,
  });

  final String? homePath;
  final int maxLines;
  final DateTime Function()? now;

  String get logRootPath => _joinPath(
        _homePath,
        'Library',
        'Logs',
        'com.openai.codex',
      );

  String get todayPath {
    final date = (now ?? DateTime.now)();
    return _joinPath(
      logRootPath,
      date.year.toString().padLeft(4, '0'),
      date.month.toString().padLeft(2, '0'),
      date.day.toString().padLeft(2, '0'),
    );
  }

  String get _homePath => homePath?.trim().isNotEmpty == true
      ? homePath!.trim()
      : Platform.environment['HOME'] ?? Directory.current.path;

  @override
  Future<String> readLatest() async {
    final directory = Directory(todayPath);
    if (!await directory.exists()) {
      return 'No ChatGPT log yet.\n${directory.path}';
    }

    final files = <_ChatGptLogFile>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.log')) {
        continue;
      }
      try {
        files.add(_ChatGptLogFile(
          file: entity,
          modified: await entity.lastModified(),
        ));
      } catch (_) {
        // A log can be rotated while it is being discovered.
      }
    }

    if (files.isEmpty) {
      return 'ChatGPT log is empty.\n${directory.path}';
    }

    files.sort((a, b) => a.modified.compareTo(b.modified));
    final lines = <String>[];
    for (final entry in files) {
      try {
        lines.addAll(await entry.file.readAsLines());
      } catch (_) {
        // A log can be rotated or removed between list and read.
      }
    }

    if (lines.isEmpty) {
      return 'ChatGPT log is empty.\n${directory.path}';
    }
    final start = lines.length > maxLines ? lines.length - maxLines : 0;
    return lines.sublist(start).join('\n');
  }

  @override
  Future<void> clear() async {
    // Never truncate the official ChatGPT logs. Opening the panel only
    // resets the displayed view through the next readLatest call.
  }
}

class _ChatGptLogFile {
  const _ChatGptLogFile({required this.file, required this.modified});

  final File file;
  final DateTime modified;
}

String _joinPath(String first, String second, [String? third, String? fourth]) {
  final parts = <String>[first, second];
  if (third != null) {
    parts.add(third);
  }
  if (fourth != null) {
    parts.add(fourth);
  }
  return parts.join(Platform.pathSeparator);
}

enum _ToolbarHitTestTarget {
  shell,
  gatewayLog,
  companyAccounts,
  modelMenu,
  petMenu,
  testToolsMenu,
  chatSkinMenu,
}

class _ToolbarHitTestKeys {
  _ToolbarHitTestKeys()
      : _keys = {
          for (final target in _ToolbarHitTestTarget.values)
            target: GlobalKey(),
        };

  final Map<_ToolbarHitTestTarget, GlobalKey> _keys;

  GlobalKey operator [](_ToolbarHitTestTarget target) => _keys[target]!;
}

class _NativeToolbarHitTestRegions extends StatefulWidget {
  const _NativeToolbarHitTestRegions({
    required this.activeTargets,
    required this.builder,
  });

  final Set<_ToolbarHitTestTarget> activeTargets;
  final Widget Function(_ToolbarHitTestKeys keys) builder;

  @override
  State<_NativeToolbarHitTestRegions> createState() =>
      _NativeToolbarHitTestRegionsState();
}

class _NativeToolbarHitTestRegionsState
    extends State<_NativeToolbarHitTestRegions> {
  static const _channel = MethodChannel('follow_codex/hit_test_regions');

  final _ToolbarHitTestKeys _keys = _ToolbarHitTestKeys();

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(_NativeToolbarHitTestRegions oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleSync();
  }

  void _scheduleSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncRegions();
      }
    });
  }

  Future<void> _syncRegions() async {
    final rootBox = context.findRenderObject() as RenderBox?;
    if (rootBox == null || !rootBox.hasSize) {
      return;
    }

    final regions = <Map<String, double>>[];
    for (final target in widget.activeTargets) {
      final box =
          _keys[target].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || !box.attached) {
        continue;
      }
      final localOrigin = box.localToGlobal(Offset.zero, ancestor: rootBox);
      regions.add({
        'x': localOrigin.dx,
        'y': localOrigin.dy,
        'width': box.size.width,
        'height': box.size.height,
      });
    }

    try {
      await _channel.invokeMethod<void>('setRegions', regions);
    } on MissingPluginException {
      // Widget tests do not load the macOS host channel.
    } on PlatformException {
      // Keep the toolbar usable if the native host is unavailable during exit.
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(_keys);
}

class ToolbarBar extends StatelessWidget {
  const ToolbarBar({
    required this.state,
    required this.palette,
    required this.onSelectPersonal,
    required this.onSelectCompany,
    required this.onSelectDeepSeek,
    required this.onSelectGlm,
    required this.onSelectQwen,
    required this.onToggleHosts,
    required this.onToggleLogs,
    required this.onExit,
    required this.hostsTooltip,
    required this.feedbackMessage,
    required this.status,
    required this.gatewayLogText,
    required this.logsVisible,
    super.key,
    this.onShowCompanyAccounts = _ignoreTap,
    this.onShowDeepSeekModels = _ignoreTap,
    this.onShowGlmModels = _ignoreTap,
    this.onShowQwenModels = _ignoreTap,
    this.onToggleProviderAutoSync = _ignoreTap,
    this.onTogglePetAnimation = _ignoreTap,
    this.onShowPetAnimationMenu = _ignoreTap,
    this.onShowTestToolsMenu = _ignoreTap,
    this.onApplyTestToolbarMenu = _ignoreTap,
    this.onToggleChatSkin = _ignoreTap,
    this.onShowChatSkinMenu = _ignoreTap,
    this.onShowProviderStatus = _ignoreTap,
    this.providerSyncTooltip = 'Auto sync on',
    this.petAnimationEnabled = false,
    this.petAnimationMenuVisible = false,
    this.petAnimationMode = PetAnimationMode.catChasesMouse,
    this.onSelectPetAnimationMode,
    this.testToolsMenuVisible = false,
    this.chatSkinMenuVisible = false,
    this.skinPackages,
    this.onSelectChatSkinPackage,
    this.onRestoreDefaultChatSkin,
    this.onSelectGatewayModel,
    this.modelMenuProvider,
    this.modelMenuModels = const [],
    this.selectedGatewayModel,
    this.companyAccountsVisible = false,
    this.companyAccountSession = CompanyAccountSession.empty,
    this.companyAccounts = const [],
    this.companyUsageRanking = const [],
    this.companyAccountsLoading = false,
    this.companyAccountMessage,
    this.providerStatusVisible = false,
    this.providerStatusLoading = false,
    this.providerStatus,
    this.showModelButtons = true,
    this.onCompanyLogin,
    this.onRefreshCompanyAccounts,
  });

  final ToolbarState state;
  final ToolbarPalette palette;
  final VoidCallback onSelectPersonal;
  final VoidCallback onSelectCompany;
  final VoidCallback onShowCompanyAccounts;
  final VoidCallback onSelectDeepSeek;
  final VoidCallback onShowDeepSeekModels;
  final VoidCallback onSelectGlm;
  final VoidCallback onShowGlmModels;
  final VoidCallback onSelectQwen;
  final VoidCallback onShowQwenModels;
  final VoidCallback onToggleHosts;
  final VoidCallback onToggleProviderAutoSync;
  final VoidCallback onTogglePetAnimation;
  final VoidCallback onShowPetAnimationMenu;
  final VoidCallback onShowTestToolsMenu;
  final VoidCallback onApplyTestToolbarMenu;
  final VoidCallback onToggleChatSkin;
  final VoidCallback onShowChatSkinMenu;
  final VoidCallback onShowProviderStatus;
  final VoidCallback onToggleLogs;
  final VoidCallback onExit;
  final String hostsTooltip;
  final String providerSyncTooltip;
  final bool petAnimationEnabled;
  final bool petAnimationMenuVisible;
  final PetAnimationMode petAnimationMode;
  final ValueChanged<PetAnimationMode>? onSelectPetAnimationMode;
  final bool testToolsMenuVisible;
  final bool chatSkinMenuVisible;
  final List<ChatSkinPackage>? skinPackages;
  final ValueChanged<ChatSkinPackage>? onSelectChatSkinPackage;
  final VoidCallback? onRestoreDefaultChatSkin;
  final String? feedbackMessage;
  final ToolbarServiceStatus status;
  final String gatewayLogText;
  final bool logsVisible;
  final void Function(ActiveModel provider, String model)? onSelectGatewayModel;
  final ActiveModel? modelMenuProvider;
  final List<String> modelMenuModels;
  final String? selectedGatewayModel;
  final bool companyAccountsVisible;
  final CompanyAccountSession companyAccountSession;
  final List<CompanyAccount> companyAccounts;
  final List<CompanyUsageRankingEntry> companyUsageRanking;
  final bool companyAccountsLoading;
  final String? companyAccountMessage;
  final bool providerStatusVisible;
  final bool providerStatusLoading;
  final CodexProviderStatus? providerStatus;
  final bool showModelButtons;
  final void Function(String email, String password)? onCompanyLogin;
  final VoidCallback? onRefreshCompanyAccounts;

  @override
  Widget build(BuildContext context) {
    final activeTargets = <_ToolbarHitTestTarget>{
      _ToolbarHitTestTarget.shell,
      if (logsVisible) _ToolbarHitTestTarget.gatewayLog,
      if (companyAccountsVisible) _ToolbarHitTestTarget.companyAccounts,
      if (modelMenuProvider != null && onSelectGatewayModel != null)
        _ToolbarHitTestTarget.modelMenu,
      if (petAnimationMenuVisible && onSelectPetAnimationMode != null)
        _ToolbarHitTestTarget.petMenu,
      if (testToolsMenuVisible) _ToolbarHitTestTarget.testToolsMenu,
      if (chatSkinMenuVisible &&
          onSelectChatSkinPackage != null &&
          onRestoreDefaultChatSkin != null)
        _ToolbarHitTestTarget.chatSkinMenu,
    };

    return _NativeToolbarHitTestRegions(
      activeTargets: activeTargets,
      builder: (keys) => SizedBox(
        width: ToolbarMetrics.canvasWidth,
        height: ToolbarMetrics.canvasHeight,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: [
            Positioned(
              top: ToolbarMetrics.statusTopInset,
              child: Container(
                key: keys[_ToolbarHitTestTarget.shell],
                width: ToolbarMetrics.width,
                padding: const EdgeInsets.symmetric(
                  vertical: ToolbarMetrics.verticalPadding,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [palette.shellTop, palette.shellBottom],
                  ),
                  borderRadius: BorderRadius.circular(ToolbarMetrics.radius),
                  border: Border.all(color: palette.shellBorder),
                  boxShadow: [
                    BoxShadow(
                      color: palette.shellShadow,
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ToolbarIconButton(
                      tooltip: 'Personal GPT',
                      selected:
                          state.activeSelection == ActiveSelection.personal,
                      palette: palette,
                      paths: LucideIcons.user,
                      onPressed: onSelectPersonal,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: 'Company GPT',
                      selected:
                          state.activeSelection == ActiveSelection.company,
                      palette: palette,
                      paths: LucideIcons.building2,
                      onPressed: onSelectCompany,
                      onSecondaryTap: onShowCompanyAccounts,
                    ),
                    if (showModelButtons) ...[
                      const SizedBox(height: ToolbarMetrics.itemGap),
                      ToolbarIconButton(
                        tooltip: 'DeepSeek',
                        selected:
                            state.activeSelection == ActiveSelection.deepSeek,
                        palette: palette,
                        svgAssetPath: 'assets/icons/deepseek.svg',
                        onPressed: onSelectDeepSeek,
                        onSecondaryTap: onShowDeepSeekModels,
                        showTooltip: false,
                      ),
                      const SizedBox(height: ToolbarMetrics.itemGap),
                      ToolbarIconButton(
                        tooltip: 'GLM',
                        selected: state.activeSelection == ActiveSelection.glm,
                        palette: palette,
                        svgAssetPath: 'assets/icons/chatglm.svg',
                        svgScale: 0.8,
                        onPressed: onSelectGlm,
                        onSecondaryTap: onShowGlmModels,
                        showTooltip: false,
                      ),
                      const SizedBox(height: ToolbarMetrics.itemGap),
                      ToolbarIconButton(
                        tooltip: 'Qwen',
                        selected: state.activeSelection == ActiveSelection.qwen,
                        palette: palette,
                        svgAssetPath: 'assets/icons/qwen.svg',
                        onPressed: onSelectQwen,
                        onSecondaryTap: onShowQwenModels,
                        showTooltip: false,
                      ),
                    ],
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: hostsTooltip,
                      activeGold: state.hostsEnabled,
                      palette: palette,
                      paths: LucideIcons.globe,
                      onPressed: onToggleHosts,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: providerSyncTooltip,
                      activeGold: state.providerAutoSyncEnabled,
                      palette: palette,
                      svgAssetPath: 'assets/icons/sync.svg',
                      onPressed: onToggleProviderAutoSync,
                      onSecondaryTap: onShowProviderStatus,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip:
                          petAnimationEnabled ? 'Pet hunt on' : 'Pet hunt off',
                      activeGold: petAnimationEnabled,
                      palette: palette,
                      paths: LucideIcons.pawPrint,
                      onPressed: onTogglePetAnimation,
                      onSecondaryTap: onShowPetAnimationMenu,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: '测试',
                      selected: testToolsMenuVisible,
                      palette: palette,
                      paths: LucideIcons.testTube,
                      onPressed: onShowTestToolsMenu,
                      onSecondaryTap: onShowTestToolsMenu,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: '皮肤',
                      selected: state.chatSkinApplied,
                      palette: palette,
                      paths: LucideIcons.paintbrush,
                      onPressed: onToggleChatSkin,
                      onSecondaryTap: onShowChatSkinMenu,
                      showTooltip: false,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: 'Gateway log',
                      selected: logsVisible,
                      palette: palette,
                      paths: LucideIcons.fileText,
                      onPressed: onToggleLogs,
                    ),
                    const SizedBox(height: ToolbarMetrics.itemGap),
                    ToolbarIconButton(
                      tooltip: 'Hide to tray',
                      palette: palette,
                      paths: LucideIcons.x,
                      onPressed: onExit,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: ToolbarMetrics.buttonSize + ToolbarMetrics.toastGap,
              child: FeedbackToast(
                message: feedbackMessage,
                palette: palette,
              ),
            ),
            Positioned(
              left: ToolbarMetrics.logPanelLeft,
              top: ToolbarMetrics.logPanelTop,
              child: KeyedSubtree(
                key: keys[_ToolbarHitTestTarget.gatewayLog],
                child: GatewayLogPanel(
                  visible: logsVisible,
                  text: gatewayLogText,
                  palette: palette,
                ),
              ),
            ),
            if (providerStatusVisible)
              Positioned(
                left: ToolbarMetrics.logPanelLeft,
                top: _providerStatusPanelTop(),
                child: ProviderStatusPanel(
                  palette: palette,
                  loading: providerStatusLoading,
                  status: providerStatus,
                ),
              ),
            if (modelMenuProvider != null && onSelectGatewayModel != null)
              Positioned(
                left: ToolbarMetrics.logPanelLeft,
                top: _modelMenuTop(modelMenuProvider!),
                child: KeyedSubtree(
                  key: keys[_ToolbarHitTestTarget.modelMenu],
                  child: ModelChoicePanel(
                    provider: modelMenuProvider!,
                    palette: palette,
                    models: modelMenuModels,
                    selectedModel: selectedGatewayModel,
                    onSelected: (model) {
                      onSelectGatewayModel!(modelMenuProvider!, model);
                    },
                  ),
                ),
              ),
            if (petAnimationMenuVisible && onSelectPetAnimationMode != null)
              Positioned(
                left: ToolbarMetrics.logPanelLeft,
                top: _petAnimationMenuTop(),
                child: KeyedSubtree(
                  key: keys[_ToolbarHitTestTarget.petMenu],
                  child: PetAnimationChoicePanel(
                    palette: palette,
                    selectedMode: petAnimationMode,
                    onSelected: onSelectPetAnimationMode!,
                  ),
                ),
              ),
            if (testToolsMenuVisible)
              Positioned(
                left: ToolbarMetrics.logPanelLeft,
                top: _testToolsMenuTop(),
                child: KeyedSubtree(
                  key: keys[_ToolbarHitTestTarget.testToolsMenu],
                  child: TestToolsChoicePanel(
                    palette: palette,
                    onApplyToolbarMenu: onApplyTestToolbarMenu,
                  ),
                ),
              ),
            if (chatSkinMenuVisible &&
                onSelectChatSkinPackage != null &&
                onRestoreDefaultChatSkin != null)
              Positioned(
                left: ToolbarMetrics.logPanelLeft,
                top: _chatSkinMenuTop(),
                child: KeyedSubtree(
                  key: keys[_ToolbarHitTestTarget.chatSkinMenu],
                  child: ChatSkinChoicePanel(
                    palette: palette,
                    selectedSkinId: state.chatSkinId,
                    applied: state.chatSkinApplied,
                    skinPackages: skinPackages,
                    onSelectedPackage: onSelectChatSkinPackage,
                    onRestoreDefault: onRestoreDefaultChatSkin!,
                  ),
                ),
              ),
            Positioned(
              left: ToolbarMetrics.logPanelLeft,
              top: _companyPanelTop(),
              child: KeyedSubtree(
                key: keys[_ToolbarHitTestTarget.companyAccounts],
                child: CompanyAccountPanel(
                  visible: companyAccountsVisible,
                  palette: palette,
                  session: companyAccountSession,
                  accounts: companyAccounts,
                  usageRanking: companyUsageRanking,
                  loading: companyAccountsLoading,
                  message: companyAccountMessage,
                  onLogin: onCompanyLogin,
                  onRefresh: onRefreshCompanyAccounts,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _companyPanelTop() {
    return ToolbarMetrics.statusTopInset +
        ToolbarMetrics.verticalPadding +
        (ToolbarMetrics.buttonSize + ToolbarMetrics.itemGap) +
        1;
  }

  double _providerStatusPanelTop() {
    const index = 6;
    return ToolbarMetrics.statusTopInset +
        ToolbarMetrics.verticalPadding +
        (ToolbarMetrics.buttonSize + ToolbarMetrics.itemGap) * index +
        1;
  }

  double _modelMenuTop(ActiveModel provider) {
    final index = switch (provider) {
      ActiveModel.deepSeek => 2,
      ActiveModel.glm => 3,
      ActiveModel.qwen => 4,
    };
    return ToolbarMetrics.statusTopInset +
        ToolbarMetrics.verticalPadding +
        (ToolbarMetrics.buttonSize + ToolbarMetrics.itemGap) * index +
        1;
  }

  double _petAnimationMenuTop() {
    final index = showModelButtons ? 7 : 4;
    return ToolbarMetrics.statusTopInset +
        ToolbarMetrics.verticalPadding +
        (ToolbarMetrics.buttonSize + ToolbarMetrics.itemGap) * index +
        1;
  }

  double _chatSkinMenuTop() {
    final index = showModelButtons ? 9 : 6;
    return ToolbarMetrics.statusTopInset +
        ToolbarMetrics.verticalPadding +
        (ToolbarMetrics.buttonSize + ToolbarMetrics.itemGap) * index +
        1;
  }

  double _testToolsMenuTop() {
    final index = showModelButtons ? 8 : 5;
    return ToolbarMetrics.statusTopInset +
        ToolbarMetrics.verticalPadding +
        (ToolbarMetrics.buttonSize + ToolbarMetrics.itemGap) * index +
        1;
  }
}

class ProviderStatusPanel extends StatelessWidget {
  const ProviderStatusPanel({
    required this.palette,
    required this.loading,
    super.key,
    this.status,
  });

  final ToolbarPalette palette;
  final bool loading;
  final CodexProviderStatus? status;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final text = loading
        ? 'Loading provider status...'
        : (status?.rawText.trim().isNotEmpty ?? false)
            ? status!.rawText.trimRight()
            : (status?.error ?? 'No provider status output.');
    final light = palette.tooltipFill == Colors.white;
    final panelColor = light ? Colors.white : const Color(0xff101010);
    final textColor = light ? palette.tooltipText : const Color(0xffeeeeee);
    return Container(
      key: const ValueKey('provider-status-panel'),
      constraints: const BoxConstraints(
        minWidth: 520,
        maxWidth: 640,
        maxHeight: 420,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: palette.shellBorder.withValues(alpha: 0.42),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.floatingShadow,
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          text,
          style: TextStyle(
            color: textColor,
            fontFamily: 'Consolas',
            fontSize: 11.5,
            height: 1.28,
          ),
        ),
      ),
    );
  }
}

class GatewayLogPanel extends StatefulWidget {
  const GatewayLogPanel({
    required this.visible,
    required this.text,
    required this.palette,
    super.key,
  });

  final bool visible;
  final String text;
  final ToolbarPalette palette;

  @override
  State<GatewayLogPanel> createState() => _GatewayLogPanelState();
}

class CompanyAccountPanel extends StatefulWidget {
  const CompanyAccountPanel({
    required this.visible,
    required this.palette,
    required this.session,
    required this.accounts,
    required this.loading,
    super.key,
    this.usageRanking = const [],
    this.message,
    this.onLogin,
    this.onRefresh,
  });

  final bool visible;
  final ToolbarPalette palette;
  final CompanyAccountSession session;
  final List<CompanyAccount> accounts;
  final List<CompanyUsageRankingEntry> usageRanking;
  final bool loading;
  final String? message;
  final void Function(String email, String password)? onLogin;
  final VoidCallback? onRefresh;

  @override
  State<CompanyAccountPanel> createState() => _CompanyAccountPanelState();
}

class _CompanyAccountPanelState extends State<CompanyAccountPanel> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  bool _rankingExpanded = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.session.email);
    _passwordController = TextEditingController(text: widget.session.password);
  }

  @override
  void didUpdateWidget(CompanyAccountPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.email != widget.session.email &&
        _emailController.text != widget.session.email) {
      _emailController.text = widget.session.email;
    }
    if (oldWidget.session.password != widget.session.password &&
        _passwordController.text != widget.session.password) {
      _passwordController.text = widget.session.password;
    }
    if (!widget.visible || widget.usageRanking.isEmpty) {
      _rankingExpanded = false;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showLogin = !widget.session.hasLogin;
    return IgnorePointer(
      ignoring: !widget.visible,
      child: AnimatedOpacity(
        opacity: widget.visible ? 1 : 0,
        duration: const Duration(milliseconds: 120),
        child: AnimatedSlide(
          offset: widget.visible ? Offset.zero : const Offset(-0.02, 0),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Container(
            key: const ValueKey('company-account-panel'),
            constraints: const BoxConstraints(maxWidth: 288, maxHeight: 650),
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
            decoration: BoxDecoration(
              color: widget.palette.tooltipFill,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: widget.palette.floatingShadow,
                  blurRadius: 16,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showLogin)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _CompanyInput(
                                key: const ValueKey('company-account-email'),
                                controller: _emailController,
                                hint: 'email',
                                palette: widget.palette,
                              ),
                              const SizedBox(height: 7),
                              _CompanyInput(
                                key: const ValueKey('company-account-password'),
                                controller: _passwordController,
                                hint: 'password',
                                palette: widget.palette,
                                obscureText: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _CompanyPanelButton(
                          key: const ValueKey('company-account-login'),
                          text: widget.loading ? '...' : 'Login',
                          palette: widget.palette,
                          onTap: widget.loading
                              ? null
                              : () => widget.onLogin?.call(
                                    _emailController.text.trim(),
                                    _passwordController.text,
                                  ),
                        ),
                      ],
                    ),
                  if (widget.message != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      widget.message!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xffffd36a),
                        fontSize: 10.5,
                        height: 1.25,
                      ),
                    ),
                  ],
                  if (showLogin && widget.accounts.isNotEmpty)
                    const SizedBox(height: 10),
                  for (var index = 0; index < widget.accounts.length; index++)
                    CompanyAccountRow(
                      account: widget.accounts[index],
                      palette: widget.palette,
                      bottomPadding:
                          index == widget.accounts.length - 1 ? 0 : 14,
                    ),
                  if (widget.usageRanking.isNotEmpty) ...[
                    if (widget.accounts.isNotEmpty) const SizedBox(height: 10),
                    CompanyUsageRankingSection(
                      entries: widget.usageRanking,
                      palette: widget.palette,
                      expanded: _rankingExpanded,
                      onToggle: () {
                        setState(() {
                          _rankingExpanded = !_rankingExpanded;
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompanyInput extends StatefulWidget {
  const _CompanyInput({
    required this.controller,
    required this.hint,
    required this.palette,
    super.key,
    this.obscureText = false,
  });

  final TextEditingController controller;
  final String hint;
  final ToolbarPalette palette;
  final bool obscureText;

  @override
  State<_CompanyInput> createState() => _CompanyInputState();
}

class _CompanyInputState extends State<_CompanyInput> {
  late final FocusNode _focusNode;
  bool _hovering = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()
      ..addListener(() {
        if (mounted) {
          setState(() {});
        }
      });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final light = palette.tooltipFill == Colors.white;
    final themeBorderColor = palette.selectedFill;
    final defaultBorderColor = light
        ? palette.shellBorder.withValues(alpha: 0.38)
        : palette.shellBorder.withValues(alpha: 0.48);
    final activeBorderColor = themeBorderColor.withValues(
      alpha: _focusNode.hasFocus ? 1 : 0.72,
    );
    final borderColor = (_hovering || _focusNode.hasFocus)
        ? activeBorderColor
        : defaultBorderColor;
    final fillColor =
        light ? Colors.white : Colors.black.withValues(alpha: 0.10);

    return MouseRegion(
      onEnter: (_) => setState(() {
        _hovering = true;
      }),
      onExit: (_) => setState(() {
        _hovering = false;
      }),
      child: SizedBox(
        height: 28,
        child: TextField(
          controller: widget.controller,
          focusNode: _focusNode,
          obscureText: widget.obscureText,
          cursorColor: themeBorderColor,
          style: TextStyle(
            color: palette.tooltipText,
            fontSize: 11,
            fontWeight: FontWeight.w100,
            height: 1,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(
              color: palette.tooltipText.withValues(alpha: 0.45),
              fontSize: 10,
            ),
            filled: true,
            fillColor: fillColor,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide(color: activeBorderColor, width: 1.1),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompanyPanelButton extends StatelessWidget {
  const _CompanyPanelButton({
    required this.text,
    required this.palette,
    super.key,
    this.onTap,
  });

  final String text;
  final ToolbarPalette palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 58,
        height: 63,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onTap == null
              ? palette.shellBorder.withValues(alpha: 0.18)
              : palette.selectedFill.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: onTap == null
                ? palette.tooltipText.withValues(alpha: 0.58)
                : Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w100,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class CompanyAccountRow extends StatelessWidget {
  const CompanyAccountRow({
    required this.account,
    required this.palette,
    super.key,
    this.bottomPadding = 14,
  });

  final CompanyAccount account;
  final ToolbarPalette palette;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final windows = account.usageWindows.isNotEmpty
        ? account.usageWindows
        : [
            CompanyUsageWindow(
              label: account.window.isEmpty ? '0' : account.window,
              usagePercent: account.usagePercent,
              remaining: account.remaining.isEmpty ? '0' : account.remaining,
            ),
          ];
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < windows.length; index++)
            CompanyUsageWindowRow(
              key: ValueKey('company-usage-window-${windows[index].label}'),
              usageWindow: windows[index],
              palette: palette,
              leadingText:
                  _formatRequests(windows[index].requests ?? account.requests),
              capacityText:
                  _formatTokens(windows[index].tokens ?? account.tokens),
              balanceAText:
                  'A \$${(windows[index].balanceA ?? account.balanceA).toStringAsFixed(2)}',
              balanceUText:
                  'U \$${(windows[index].balanceU ?? account.balanceU).toStringAsFixed(2)}',
              bottomPadding: index == windows.length - 1 ? 0 : 14,
            ),
        ],
      ),
    );
  }

  String _formatRequests(int requests) {
    if (requests >= 1000000) {
      return '${(requests / 1000000).toStringAsFixed(1)}M req';
    }
    if (requests >= 1000) {
      return '${(requests / 1000).toStringAsFixed(1)}K req';
    }
    return '$requests req';
  }

  String _formatTokens(int tokens) {
    if (tokens >= 1000000000) {
      return '${(tokens / 1000000000).toStringAsFixed(1)}B';
    }
    if (tokens >= 1000000) {
      return '${(tokens / 1000000).toStringAsFixed(1)}M';
    }
    if (tokens >= 1000) {
      return '${(tokens / 1000).toStringAsFixed(1)}K';
    }
    return tokens.toString();
  }
}

class CompanyUsageRankingSection extends StatelessWidget {
  const CompanyUsageRankingSection({
    required this.entries,
    required this.palette,
    required this.expanded,
    required this.onToggle,
    super.key,
  });

  final List<CompanyUsageRankingEntry> entries;
  final ToolbarPalette palette;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final light = palette.tooltipFill == Colors.white;
    final triggerFill =
        light ? const Color(0xfff8fafc) : const Color(0xff19201d);
    final triggerBorder =
        light ? const Color(0xffe5e7eb) : Colors.white.withValues(alpha: 0.08);
    final titleColor =
        light ? const Color(0xff334155) : const Color(0xffd8dfdc);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: const ValueKey('company-usage-ranking-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: triggerFill,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: triggerBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Today\'s usage ranking',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                    ),
                  ),
                ),
                Text(
                  expanded ? 'Cost ▴' : 'Cost ▾',
                  style: const TextStyle(
                    color: Color(0xfff5cc5c),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Column(
              children: [
                for (var index = 0;
                    index < entries.length.clamp(0, 10);
                    index++)
                  CompanyUsageRankingRow(
                    entry: entries[index],
                    rank: index + 1,
                    palette: palette,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class CompanyUsageRankingRow extends StatelessWidget {
  const CompanyUsageRankingRow({
    required this.entry,
    required this.rank,
    required this.palette,
    super.key,
  });

  final CompanyUsageRankingEntry entry;
  final int rank;
  final ToolbarPalette palette;

  Color get rankColor {
    return switch (rank) {
      1 => const Color(0xfff6c85f),
      2 => const Color(0xffc4ccd8),
      3 => const Color(0xffc98d5b),
      _ => const Color(0xff405149),
    };
  }

  @override
  Widget build(BuildContext context) {
    final light = palette.tooltipFill == Colors.white;
    final nameColor = light ? const Color(0xff1f2937) : const Color(0xffe4ebe7);
    final mutedColor =
        light ? const Color(0xff64748b) : const Color(0xff8d9a94);
    final valueColor =
        light ? const Color(0xff047857) : const Color(0xff7dd3bd);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: light
                ? const Color(0x80e5e7eb)
                : Colors.white.withValues(alpha: 0.045),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            key: ValueKey('company-usage-ranking-rank-$rank'),
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: rankColor,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              '$rank',
              style: TextStyle(
                color: rank <= 3 ? const Color(0xff0d1110) : Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              entry.name.isEmpty ? entry.apiKeyId : entry.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: nameColor,
                fontSize: 10,
                fontWeight: FontWeight.w500,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 50,
            child: Text(
              '\$${entry.todayActualCost.toStringAsFixed(2)}',
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: valueColor,
                fontSize: 10,
                fontWeight: FontWeight.w500,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 48,
            child: Text(
              entry.lastUsedLabel.trim().isEmpty ? '--' : entry.lastUsedLabel,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: mutedColor,
                fontSize: 9,
                fontWeight: FontWeight.w400,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CompanyUsageWindowRow extends StatelessWidget {
  const CompanyUsageWindowRow({
    required this.usageWindow,
    required this.palette,
    super.key,
    this.leadingText = '',
    this.capacityText = '',
    this.balanceAText = '',
    this.balanceUText = '',
    this.bottomPadding = 14,
  });

  final CompanyUsageWindow usageWindow;
  final ToolbarPalette palette;
  final String leadingText;
  final String capacityText;
  final String balanceAText;
  final String balanceUText;
  final double bottomPadding;

  Color get statusColor {
    final percent = usageWindow.usagePercent;
    if (percent >= 100) {
      return const Color(0xffff5d5d);
    }
    if (percent >= 80) {
      return const Color(0xfff59e0b);
    }
    return const Color(0xff10b981);
  }

  @override
  Widget build(BuildContext context) {
    final percent = usageWindow.usagePercent.clamp(0, 100);
    final light = palette.tooltipFill == Colors.white;
    final metricColor =
        light ? const Color(0xff64748b) : const Color(0xff9ca3af);
    final badgeFill = light
        ? (usageWindow.label == '7d'
            ? const Color(0xffd1fae5)
            : const Color(0xffe0e7ff))
        : (usageWindow.label == '7d'
            ? const Color(0x66064e3b)
            : const Color(0x66312e81));
    final badgeText = light
        ? (usageWindow.label == '7d'
            ? const Color(0xff047857)
            : const Color(0xff4338ca))
        : (usageWindow.label == '7d'
            ? const Color(0xff6ee7b7)
            : const Color(0xffc7d2fe));
    final progressTrack =
        light ? const Color(0xffe5e7eb) : const Color(0xff374151);
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _MetricText(
                text: leadingText.isEmpty ? '0 req' : leadingText,
                width: 64,
                color: metricColor,
              ),
              const SizedBox(width: 6),
              _MetricText(
                text: capacityText.isEmpty ? '0' : capacityText,
                width: 50,
                color: metricColor,
              ),
              const SizedBox(width: 6),
              _MetricText(
                text: balanceAText.isEmpty ? 'A \$0.00' : balanceAText,
                width: 72,
                color: metricColor,
              ),
              const SizedBox(width: 6),
              _MetricText(
                text: balanceUText.isEmpty ? 'U \$0.00' : balanceUText,
                width: 72,
                color: metricColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _WindowBadge(
                text: usageWindow.label,
                color: badgeFill,
                foreground: badgeText,
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 42,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    value: percent / 100,
                    backgroundColor: progressTrack,
                    valueColor: AlwaysStoppedAnimation(statusColor),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 30,
                child: Text(
                  '$percent%',
                  style: TextStyle(
                    color:
                        percent >= 80 ? const Color(0xfffacc15) : metricColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 55,
                child: Text(
                  usageWindow.remaining.isEmpty ? '0' : usageWindow.remaining,
                  style: TextStyle(
                    color: metricColor,
                    fontSize: 9,
                    fontWeight: FontWeight.w400,
                    height: 12 / 9,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricText extends StatelessWidget {
  const _MetricText({
    required this.text,
    required this.width,
    required this.color,
  });

  final String text;
  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      // ignore: avoid_unnecessary_containers
      child: Container(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w400,
            height: 12 / 9,
          ),
        ),
      ),
    );
  }
}

class _WindowBadge extends StatelessWidget {
  const _WindowBadge({
    required this.text,
    required this.color,
    required this.foreground,
  });

  final String text;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 32, maxHeight: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w500,
          height: 1,
        ),
      ),
    );
  }
}

class PetAnimationChoicePanel extends StatelessWidget {
  const PetAnimationChoicePanel({
    required this.palette,
    required this.selectedMode,
    required this.onSelected,
    super.key,
  });

  final ToolbarPalette palette;
  final PetAnimationMode selectedMode;
  final ValueChanged<PetAnimationMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('pet-animation-choice-panel'),
      constraints: const BoxConstraints(minWidth: 188, maxWidth: 188),
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: palette.tooltipFill.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: palette.shellBorder.withValues(alpha: 0.34),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.floatingShadow,
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final mode in PetAnimationMode.values)
            _PetAnimationChoiceItem(
              mode: mode,
              selected: mode == selectedMode,
              palette: palette,
              onSelected: onSelected,
            ),
        ],
      ),
    );
  }
}

class _PetAnimationChoiceItem extends StatefulWidget {
  const _PetAnimationChoiceItem({
    required this.mode,
    required this.selected,
    required this.palette,
    required this.onSelected,
  });

  final PetAnimationMode mode;
  final bool selected;
  final ToolbarPalette palette;
  final ValueChanged<PetAnimationMode> onSelected;

  @override
  State<_PetAnimationChoiceItem> createState() =>
      _PetAnimationChoiceItemState();
}

class _PetAnimationChoiceItemState extends State<_PetAnimationChoiceItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final available = widget.mode.isAvailable;
    final fill = widget.selected
        ? widget.palette.selectedFill.withValues(alpha: 0.46)
        : _hovering && available
            ? widget.palette.hoverFill.withValues(alpha: 0.16)
            : Colors.transparent;
    final foreground = available
        ? (widget.selected ? Colors.white : widget.palette.tooltipText)
        : widget.palette.tooltipText.withValues(alpha: 0.42);
    return MouseRegion(
      cursor:
          available ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: available ? () => widget.onSelected(widget.mode) : null,
        child: AnimatedContainer(
          key: ValueKey('pet-animation-choice-${widget.mode.storageValue}'),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                child: widget.selected
                    ? const Icon(Icons.check_rounded,
                        color: Colors.white, size: 15)
                    : null,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.mode.label,
                  style: TextStyle(color: foreground, fontSize: 11.5),
                ),
              ),
              if (!available)
                Text(
                  '即将推出',
                  style: TextStyle(
                    color: foreground,
                    fontSize: 9.5,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class TestToolsChoicePanel extends StatelessWidget {
  const TestToolsChoicePanel({
    required this.palette,
    required this.onApplyToolbarMenu,
    super.key,
  });

  final ToolbarPalette palette;
  final VoidCallback onApplyToolbarMenu;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('test-tools-choice-panel'),
      constraints: const BoxConstraints(minWidth: 188, maxWidth: 188),
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: palette.tooltipFill.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: palette.shellBorder.withValues(alpha: 0.34),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.floatingShadow,
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: _TestToolsChoiceItem(
        palette: palette,
        title: '顶部工具栏',
        onPressed: onApplyToolbarMenu,
      ),
    );
  }
}

class _TestToolsChoiceItem extends StatefulWidget {
  const _TestToolsChoiceItem({
    required this.palette,
    required this.title,
    required this.onPressed,
  });

  final ToolbarPalette palette;
  final String title;
  final VoidCallback onPressed;

  @override
  State<_TestToolsChoiceItem> createState() => _TestToolsChoiceItemState();
}

class _TestToolsChoiceItemState extends State<_TestToolsChoiceItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final fill = _hovering
        ? widget.palette.hoverFill.withValues(alpha: 0.16)
        : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          key: const ValueKey('test-tools-legacy-toolbar-menu'),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                child: Icon(
                  Icons.menu_open_rounded,
                  color: widget.palette.tooltipText,
                  size: 15,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(
                    color: widget.palette.tooltipText,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatSkinChoicePanel extends StatelessWidget {
  const ChatSkinChoicePanel({
    required this.palette,
    this.selectedSkinId,
    this.skinPackages,
    this.onSelectedPackage,
    required this.applied,
    required this.onRestoreDefault,
    super.key,
  });

  final ToolbarPalette palette;
  final String? selectedSkinId;
  final List<ChatSkinPackage>? skinPackages;
  final bool applied;
  final ValueChanged<ChatSkinPackage>? onSelectedPackage;
  final VoidCallback onRestoreDefault;

  @override
  Widget build(BuildContext context) {
    final packages = skinPackages ?? const <ChatSkinPackage>[];
    return Container(
      key: const ValueKey('chat-skin-choice-panel'),
      constraints: const BoxConstraints(minWidth: 190, maxWidth: 190),
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: palette.tooltipFill.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: palette.shellBorder.withValues(alpha: 0.34),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.floatingShadow,
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 228),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (packages.isEmpty)
                    const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                      child: Text('未发现皮肤包'),
                    )
                  else
                    for (final skin in packages)
                      _ChatSkinChoiceItem(
                        package: skin,
                        selected: skin.id == selectedSkinId,
                        palette: palette,
                        onSelected: (package) {
                          final selectPackage = onSelectedPackage;
                          if (selectPackage != null) {
                            selectPackage(package);
                          }
                        },
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 3),
          _ChatSkinRestoreItem(
            palette: palette,
            enabled: applied,
            onRestoreDefault: onRestoreDefault,
          ),
        ],
      ),
    );
  }
}

class _ChatSkinChoiceItem extends StatefulWidget {
  const _ChatSkinChoiceItem({
    required this.package,
    required this.selected,
    required this.palette,
    required this.onSelected,
  });

  final ChatSkinPackage package;
  final bool selected;
  final ToolbarPalette palette;
  final ValueChanged<ChatSkinPackage> onSelected;

  @override
  State<_ChatSkinChoiceItem> createState() => _ChatSkinChoiceItemState();
}

class _ChatSkinChoiceItemState extends State<_ChatSkinChoiceItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final fill = widget.selected
        ? widget.palette.selectedFill.withValues(alpha: 0.46)
        : _hovering
            ? widget.palette.hoverFill.withValues(alpha: 0.16)
            : Colors.transparent;
    final foreground =
        widget.selected ? Colors.white : widget.palette.tooltipText;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelected(widget.package),
        child: AnimatedContainer(
          key: ValueKey(
            'chat-skin-choice-${widget.package.id}',
          ),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                child: widget.selected
                    ? const Icon(Icons.check_rounded,
                        color: Colors.white, size: 15)
                    : null,
              ),
              const SizedBox(width: 4),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Color(int.parse(
                    '0xaa${widget.package.swatchColor.substring(1)}',
                  )),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: foreground.withValues(alpha: 0.32)),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  widget.package.name,
                  style: TextStyle(color: foreground, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatSkinRestoreItem extends StatefulWidget {
  const _ChatSkinRestoreItem({
    required this.palette,
    required this.enabled,
    required this.onRestoreDefault,
  });

  final ToolbarPalette palette;
  final bool enabled;
  final VoidCallback onRestoreDefault;

  @override
  State<_ChatSkinRestoreItem> createState() => _ChatSkinRestoreItemState();
}

class _ChatSkinRestoreItemState extends State<_ChatSkinRestoreItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final foreground = widget.enabled
        ? widget.palette.tooltipText
        : widget.palette.tooltipText.withValues(alpha: 0.42);
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onRestoreDefault : null,
        child: AnimatedContainer(
          key: const ValueKey('chat-skin-restore-default'),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hovering && widget.enabled
                ? widget.palette.hoverFill.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            '恢复 Codex 默认皮肤',
            style: TextStyle(color: foreground, fontSize: 11.5),
          ),
        ),
      ),
    );
  }
}

class ModelChoicePanel extends StatelessWidget {
  const ModelChoicePanel({
    required this.provider,
    required this.palette,
    required this.onSelected,
    super.key,
    this.models = const [],
    this.selectedModel,
  });

  final ActiveModel provider;
  final ToolbarPalette palette;
  final ValueChanged<String> onSelected;
  final List<String> models;
  final String? selectedModel;

  @override
  Widget build(BuildContext context) {
    final visibleModels =
        models.isEmpty ? ModelGatewaySettings.modelsFor(provider) : models;
    return Container(
      key: const ValueKey('model-choice-panel'),
      constraints: const BoxConstraints(
        minWidth: 174,
        maxWidth: 174,
        maxHeight: 420,
      ),
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: palette.tooltipFill.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: palette.shellBorder.withValues(alpha: 0.34),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.floatingShadow,
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final model in visibleModels)
              ModelChoiceItem(
                model: model,
                selected: model == selectedModel,
                palette: palette,
                onSelected: onSelected,
              ),
          ],
        ),
      ),
    );
  }
}

class ModelChoiceItem extends StatefulWidget {
  const ModelChoiceItem({
    required this.model,
    required this.selected,
    required this.palette,
    required this.onSelected,
    super.key,
  });

  final String model;
  final bool selected;
  final ToolbarPalette palette;
  final ValueChanged<String> onSelected;

  @override
  State<ModelChoiceItem> createState() => _ModelChoiceItemState();
}

class _ModelChoiceItemState extends State<ModelChoiceItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final fill = widget.selected
        ? widget.palette.selectedFill.withValues(alpha: 0.46)
        : _hovering
            ? widget.palette.hoverFill.withValues(alpha: 0.16)
            : Colors.transparent;
    final foreground =
        widget.selected ? Colors.white : widget.palette.tooltipText;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelected(widget.model),
        child: AnimatedContainer(
          key: ValueKey('model-choice-item-${widget.model}'),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 11,
                child: widget.selected
                    ? CustomPaint(
                        key: ValueKey('model-choice-check-${widget.model}'),
                        size: const Size.square(11),
                        painter: const _CheckMarkPainter(Colors.white),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  widget.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontFamily: 'Consolas',
                    fontSize: 10.5,
                    height: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckMarkPainter extends CustomPainter {
  const _CheckMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.18, size.height * 0.54)
      ..lineTo(size.width * 0.42, size.height * 0.76)
      ..lineTo(size.width * 0.84, size.height * 0.24);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CheckMarkPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _GatewayLogPanelState extends State<GatewayLogPanel> {
  late final ScrollController _scrollController;
  double _height = ToolbarMetrics.logPanelHeight;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _resize(DragUpdateDetails details) {
    setState(() {
      _height = (_height + details.delta.dy).clamp(
        ToolbarMetrics.logPanelMinHeight,
        ToolbarMetrics.logPanelMaxHeight,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !widget.visible,
      child: AnimatedOpacity(
        opacity: widget.visible ? 1 : 0,
        duration: const Duration(milliseconds: 120),
        child: AnimatedSlide(
          offset: widget.visible ? Offset.zero : const Offset(-0.02, 0),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Container(
            key: const ValueKey('gateway-log-panel-body'),
            width: ToolbarMetrics.logPanelWidth,
            height: _height,
            decoration: BoxDecoration(
              color: widget.palette.tooltipFill.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: widget.palette.shellBorder.withValues(alpha: 0.72),
              ),
              boxShadow: [
                BoxShadow(
                  color: widget.palette.floatingShadow,
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  bottom: ToolbarMetrics.logPanelResizeHandleHeight,
                  child: ScrollbarTheme(
                    data: const ScrollbarThemeData(
                      thumbColor: WidgetStatePropertyAll(Color(0xffffd36a)),
                      thickness: WidgetStatePropertyAll(5),
                      radius: Radius.circular(6),
                    ),
                    child: Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      trackVisibility: false,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(12, 12, 22, 12),
                        child: SelectableText(
                          widget.text,
                          style: TextStyle(
                            color: widget.palette.tooltipText,
                            fontFamily: 'Consolas',
                            fontSize: 11,
                            height: 1.28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: ToolbarMetrics.logPanelResizeHandleHeight,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeUpDown,
                    child: GestureDetector(
                      key: const ValueKey('gateway-log-resize-handle'),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: _resize,
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 3,
                          decoration: BoxDecoration(
                            color: widget.palette.tooltipText
                                .withValues(alpha: 0.38),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ToolbarServiceStatus {
  const ToolbarServiceStatus.running({required int port})
      : this._(running: true, port: port);

  const ToolbarServiceStatus.failed() : this._(running: false);

  const ToolbarServiceStatus._({
    required this.running,
    this.port,
  });

  final bool running;
  final int? port;
}

class ServiceStatusDot extends StatefulWidget {
  const ServiceStatusDot({
    required this.status,
    required this.palette,
    super.key,
  });

  final ToolbarServiceStatus status;
  final ToolbarPalette palette;

  @override
  State<ServiceStatusDot> createState() => _ServiceStatusDotState();
}

class _ServiceStatusDotState extends State<ServiceStatusDot> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.status.running
        ? const Color(0xff35d07f)
        : const Color(0xffe05252);
    final message = widget.status.running
        ? 'PORT:${widget.status.port}'
        : 'Status server failed';
    final label = widget.status.running ? 'OK' : 'OFF';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: (ToolbarMetrics.width - ToolbarMetrics.statusDotSize) / 2,
            top: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: widget.palette.shellTop, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: widget.palette.floatingShadow,
                    blurRadius: 5,
                  ),
                ],
              ),
              child: const SizedBox.square(
                dimension: ToolbarMetrics.statusDotSize,
              ),
            ),
          ),
          Positioned(
            left: ToolbarMetrics.width + ToolbarMetrics.statusTooltipGap,
            top: 0,
            child: StatusTooltip(
              visible: _hovering,
              label: label,
              message: message,
              accent: color,
              palette: widget.palette,
            ),
          ),
        ],
      ),
    );
  }
}

class StatusTooltip extends StatelessWidget {
  const StatusTooltip({
    required this.visible,
    required this.label,
    required this.message,
    required this.accent,
    required this.palette,
    super.key,
  });

  final bool visible;
  final String label;
  final String message;
  final Color accent;
  final ToolbarPalette palette;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 110),
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(-0.04, 0),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: ToolbarMetrics.statusTooltipHeight,
              maxWidth: ToolbarMetrics.statusTooltipMaxWidth,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              color: palette.tooltipFill,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: accent.withValues(alpha: 0.42),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: palette.floatingShadow,
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: accent,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        color: palette.tooltipText,
                        fontSize: 10.5,
                        height: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ToolbarIconButton extends StatefulWidget {
  const ToolbarIconButton({
    required this.tooltip,
    required this.palette,
    required this.onPressed,
    super.key,
    this.paths = const [],
    this.svgAssetPath,
    this.svgHasPlate = false,
    this.svgPlateColor,
    this.svgIconColor,
    this.svgScale = 1,
    this.selected = false,
    this.activeGold = false,
    this.onSecondaryTap,
    this.showTooltip = true,
  });

  final String tooltip;
  final ToolbarPalette palette;
  final List<LucidePath> paths;
  final String? svgAssetPath;
  final bool svgHasPlate;
  final Color? svgPlateColor;
  final Color? svgIconColor;
  final double svgScale;
  final VoidCallback onPressed;
  final VoidCallback? onSecondaryTap;
  final bool selected;
  final bool activeGold;
  final bool showTooltip;

  @override
  State<ToolbarIconButton> createState() => _ToolbarIconButtonState();
}

class _ToolbarIconButtonState extends State<ToolbarIconButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final gold = widget.activeGold;
    final background = gold
        ? widget.palette.activeFill
        : selected
            ? widget.palette.selectedFill
            : _hovering
                ? widget.palette.hoverFill
                : Colors.transparent;
    final foreground = gold
        ? widget.palette.activeIcon
        : selected
            ? widget.palette.selectedIcon
            : _hovering
                ? widget.palette.iconHover
                : widget.palette.icon;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onSecondaryTap: widget.onSecondaryTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              width: ToolbarMetrics.buttonSize,
              height: ToolbarMetrics.buttonSize,
              transform: Matrix4.translationValues(_hovering ? -0.4 : 0, 0, 0),
              decoration: BoxDecoration(
                color: background,
                borderRadius:
                    BorderRadius.circular(ToolbarMetrics.buttonRadius),
                boxShadow: (selected || gold)
                    ? [
                        BoxShadow(
                          color: widget.palette.floatingShadow,
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.all(ToolbarMetrics.iconPadding),
                child: IconTheme(
                  data: IconThemeData(color: foreground),
                  child: AnimatedScale(
                    scale: _hovering ? 1.04 : 1,
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.easeOutCubic,
                    child: widget.svgAssetPath == null
                        ? LucideIcon(
                            paths: widget.paths,
                            size: ToolbarMetrics.iconSize,
                          )
                        : _SvgToolbarIcon(
                            assetPath: widget.svgAssetPath!,
                            hasPlate: widget.svgHasPlate,
                            plateColor: widget.svgPlateColor ??
                                foreground.withValues(alpha: 0.18),
                            iconColor: widget.svgIconColor ?? foreground,
                            scale: widget.svgScale,
                          ),
                  ),
                ),
              ),
            ),
            if (widget.showTooltip)
              Positioned(
                left: ToolbarMetrics.buttonSize + ToolbarMetrics.tooltipGap,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _hovering ? 1 : 0,
                    duration: const Duration(milliseconds: 110),
                    child: AnimatedSlide(
                      offset: _hovering ? Offset.zero : const Offset(-0.06, 0),
                      duration: const Duration(milliseconds: 110),
                      curve: Curves.easeOutCubic,
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: ToolbarMetrics.tooltipHeight,
                          maxWidth: ToolbarMetrics.tooltipMaxWidth,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                        ),
                        decoration: BoxDecoration(
                          color: widget.palette.tooltipFill,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [
                            BoxShadow(
                              color: widget.palette.floatingShadow,
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            widget.tooltip,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: widget.palette.tooltipText,
                              fontSize: 11,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SvgToolbarIcon extends StatelessWidget {
  const _SvgToolbarIcon({
    required this.assetPath,
    required this.hasPlate,
    required this.plateColor,
    required this.iconColor,
    required this.scale,
  });

  final String assetPath;
  final bool hasPlate;
  final Color plateColor;
  final Color iconColor;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final iconSize = (ToolbarMetrics.iconSize - 1) * scale;
    final icon = SvgAssetIcon(
      assetPath: assetPath,
      size: iconSize,
    );
    if (!hasPlate) {
      return SizedBox.square(
        dimension: ToolbarMetrics.iconSize,
        child: Center(
          child: SizedBox.square(
            dimension: iconSize,
            child: icon,
          ),
        ),
      );
    }

    return SizedBox.square(
      dimension: ToolbarMetrics.iconSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: plateColor,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: IconTheme(
            data: IconThemeData(color: iconColor),
            child: SizedBox.square(
              dimension: iconSize,
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}

class FeedbackToast extends StatelessWidget {
  const FeedbackToast({
    required this.message,
    required this.palette,
    super.key,
  });

  final String? message;
  final ToolbarPalette palette;

  @override
  Widget build(BuildContext context) {
    final visible = message != null;

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 140),
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(-0.05, 0),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: Container(
            constraints: const BoxConstraints(
              maxWidth: ToolbarMetrics.tooltipMaxWidth,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: palette.toastFill,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: palette.floatingShadow,
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              message ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.toastText,
                fontSize: 11,
                height: 1.15,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
