import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'company_accounts.dart';
import 'company_provider_dialog.dart';
import 'codex_startup.dart';
import 'codex_provider_sync.dart';
import 'codex_theme.dart';
import 'codex_profile_config.dart';
import 'hosts_feedback_dialog.dart';
import 'hosts_toggler.dart';
import 'lucide_icon.dart';
import 'status_server.dart';
import 'svg_asset_icon.dart';
import 'toolbar_metrics.dart';
import 'toolbar_palette.dart';
import 'toolbar_state.dart';
import 'window_anchor.dart';

void _ignoreTap() {}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final startup = await const CodexStartupBootstrap().run();
  if (startup.state == CodexStartupState.codexMissing) {
    exit(0);
  }
  runApp(const FollowCodexApp());
}

class FollowCodexApp extends StatelessWidget {
  const FollowCodexApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      home: ToolbarShell(),
    );
  }
}

class ToolbarShell extends StatefulWidget {
  const ToolbarShell({
    super.key,
    this.gatewayLogReader = const GatewayLogReader(),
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
    this.providerSync,
    this.providerStatus,
    this.startCodex,
  });

  final GatewayLogReader gatewayLogReader;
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
  final Future<CodexProviderCommandResult> Function()? providerSync;
  final Future<CodexProviderCommandResult> Function()? providerStatus;
  final FutureOr<void> Function()? startCodex;

  @override
  State<ToolbarShell> createState() => _ToolbarShellState();
}

class _ToolbarShellState extends State<ToolbarShell> {
  late final CodexWindowAnchor _anchor;
  final _feedbackDialog = const HostsFeedbackDialog();
  late final CompanyProviderDialog _companyProviderDialog;
  final _hostsToggler = HostsToggler();
  late final CodexProfileRepository _profileRepository;
  late final CodexProviderSyncSettingsStore _providerSyncSettingsStore;
  final _providerSyncRunner = const CodexProviderSyncRunner();
  late final ModelGatewaySettingsStore _modelGatewaySettingsStore;
  late final CompanyAccountStore _companyAccountStore;
  late final CompanyAccountClient _companyAccountClient;
  final _statusServer = ModelGatewayServer(
    settings: DeepSeekProviderSettings.defaults,
  );
  final _themeReader = CodexThemeReader();
  final _toolbarHeight =
      ToolbarMetrics.heightForItemCount(ToolbarMetrics.itemCount);

  ToolbarState _toolbarState = const ToolbarState();
  CodexThemeMode _themeMode = CodexThemeMode.light;
  String _hostsTooltip = 'Hosts on';
  ToolbarServiceStatus _serviceStatus = const ToolbarServiceStatus.failed();
  String? _feedbackMessage;
  Timer? _feedbackTimer;
  Timer? _followTimer;
  Timer? _logRefreshTimer;
  Timer? _companyAccountRefreshTimer;
  StreamSubscription<CodexThemeMode>? _themeSubscription;
  int? _toolbarWindow;
  int? _attachedCodexWindow;
  bool _toolbarVisible = false;
  bool _firstFrameReadyForShow = false;
  bool _exiting = false;
  bool _restartingCodex = false;
  bool _hasAttachedCodexWindow = false;
  bool _logsVisible = false;
  bool _providerStatusVisible = false;
  bool _providerStatusLoading = false;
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
    _anchor = widget.anchor ?? CodexWindowAnchor();
    _profileRepository = widget.profileRepository ?? CodexProfileRepository();
    _modelGatewaySettingsStore =
        widget.modelGatewaySettingsStore ?? ModelGatewaySettingsStore();
    _companyProviderDialog = widget.companyProviderDialog;
    _providerSyncSettingsStore =
        widget.providerSyncSettingsStore ?? CodexProviderSyncSettingsStore();
    _companyAccountStore = widget.companyAccountStore ?? CompanyAccountStore();
    _companyAccountClient = widget.companyAccountClient ??
        CompanyAccountClient(
          store: _companyAccountStore,
        );
    _followTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _followCodexWindow(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _firstFrameReadyForShow = true;
      unawaited(_followCodexWindow());
    });
    _syncHostsState();
    _syncProviderAutoSyncState();
    _syncProfileState();
    unawaited(_restoreActiveModelGateway());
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
    _themeSubscription?.cancel();
    unawaited(_statusServer.stop());
    super.dispose();
  }

  Future<void> _exitToolbar() async {
    if (_exiting) {
      return;
    }
    _hideTransientPanels();
    _exiting = true;
    await _statusServer.stop();
    exit(0);
  }

  Future<void> _handleCodexClosed() async {
    if (_exiting) {
      return;
    }
    _exiting = true;
    final onCodexClosed = widget.onCodexClosed;
    if (onCodexClosed != null) {
      await onCodexClosed();
      return;
    }
    _hideTransientPanels();
    await _statusServer.stop();
    exit(0);
  }

  Future<void> _restartToolbar() async {
    if (_exiting) {
      return;
    }
    _exiting = true;
    _followTimer?.cancel();
    _followTimer = null;
    _logRefreshTimer?.cancel();
    _logRefreshTimer = null;
    _companyAccountRefreshTimer?.cancel();
    _companyAccountRefreshTimer = null;
    _hideTransientPanels();
    await _statusServer.stop();
    await _closeAttachedCodexWindow();
    final onRestartRequested = widget.onRestartRequested;
    if (onRestartRequested != null) {
      await onRestartRequested();
      return;
    }
    await Process.start(Platform.executable, const <String>[]);
    exit(0);
  }

  Future<void> _restartCodexAfterApply() async {
    if (_exiting || _restartingCodex) {
      return;
    }
    _hideTransientPanels();

    if (_toolbarState.providerAutoSyncEnabled) {
      final result =
          await (widget.providerSync?.call() ?? _providerSyncRunner.sync());
      if (!result.success) {
        stderr
            .writeln('Failed to sync provider records: ${result.displayText}');
        _showFeedback('Sync failed');
        return;
      }
      _showFeedback('Provider records synced.');
    }

    _restartingCodex = true;
    try {
      await _closeAttachedCodexWindow();
      final startCodex = widget.startCodex;
      if (startCodex != null) {
        await startCodex();
      } else {
        await _startCodex();
      }
    } catch (error) {
      _restartingCodex = false;
      stderr.writeln('Failed to restart Codex: $error');
      _showFeedback('Codex restart failed');
    }
  }

  Future<void> _startCodex() async {
    if (!Platform.isWindows) {
      return;
    }
    await Process.start(
      'explorer.exe',
      const <String>['shell:AppsFolder\\${CodexStartupBootstrap.codexAppId}'],
      mode: ProcessStartMode.detached,
    );
  }

  Future<void> _closeAttachedCodexWindow() async {
    final attachedCodexWindow = _attachedCodexWindow;
    if (attachedCodexWindow == null ||
        !await _anchor.isWindowAlive(attachedCodexWindow)) {
      return;
    }

    final closeRequested = await _anchor.closeWindow(attachedCodexWindow);
    if (!closeRequested) {
      await _anchor.terminateWindowProcess(attachedCodexWindow);
      return;
    }

    for (var attempt = 0; attempt < 25; attempt += 1) {
      if (!await _anchor.isWindowAlive(attachedCodexWindow) ||
          !await _anchor.hasAnyCodexWindow()) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await _anchor.terminateWindowProcess(attachedCodexWindow);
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

  void _hideTransientPanels() {
    if (!mounted) {
      return;
    }
    _logRefreshTimer?.cancel();
    _logRefreshTimer = null;
    _companyAccountRefreshTimer?.cancel();
    _companyAccountRefreshTimer = null;
    if (!_logsVisible &&
        !_providerStatusVisible &&
        !_providerStatusLoading &&
        _modelMenuProvider == null &&
        !_companyAccountsVisible) {
      return;
    }
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = false;
      _providerStatusLoading = false;
      _modelMenuProvider = null;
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
    if (!Platform.isWindows && !Platform.isMacOS) {
      return;
    }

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

    final hwnd = await _anchor.findCodexWindow();
    if (!await _anchor.isUsableTargetWindow(hwnd)) {
      if (toolbarWindow != null && _toolbarVisible) {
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
      return;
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
      if (!_firstFrameReadyForShow) {
        return;
      }
      if (!_toolbarVisible) {
        await _anchor.showWindow(toolbarWindow);
        _toolbarVisible = true;
      }
    }
  }

  Future<void> _toggleHosts() async {
    _hideTransientPanels();
    try {
      final result = await _hostsToggler.toggle();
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
        ),
      );
    } catch (error) {
      stderr.writeln('Failed to edit hosts: $error');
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

  Future<void> _toggleProviderAutoSync() async {
    _hideTransientPanels();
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

  Future<void> _toggleProviderStatusPanel() async {
    if (_providerStatusVisible) {
      setState(() {
        _providerStatusVisible = false;
        _providerStatusLoading = false;
      });
      return;
    }

    _hideTransientPanels();
    _logRefreshTimer?.cancel();
    _logRefreshTimer = null;
    setState(() {
      _logsVisible = false;
      _providerStatusVisible = true;
      _providerStatusLoading = true;
    });

    try {
      final result =
          await (widget.providerStatus?.call() ?? _providerSyncRunner.status());
      final status = CodexProviderStatus.parse(
        result.displayText,
        error: result.success ? null : 'codex-provider status failed',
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
    _hideTransientPanels();
    await _stopModelGateway();
    if (profile == ActiveProfile.personal) {
      await _applyPersonalProfile();
      return;
    }
    await _applyCompanyProfile();
  }

  Future<void> _applyPersonalProfile() async {
    try {
      await _profileRepository.applyPersonal();
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.selectProfile(ActiveProfile.personal);
      });
      _showFeedback('Personal config applied.');
      await _restartToolbar();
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
      );
      if (settings == null) {
        return;
      }
      await _profileRepository.applyCompany(settings);
      if (!mounted) {
        return;
      }
      setState(() {
        _toolbarState = _toolbarState.selectProfile(ActiveProfile.company);
      });
      _showFeedback('Company config applied.');
      await _restartCodexAfterApply();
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
      subtitle: 'Edit Codex DeepSeek endpoint',
      feedbackLabel: 'DeepSeek',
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
    _hideTransientPanels();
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
      await _modelGatewaySettingsStore.write(gatewaySettings);
      _statusServer.settings = gatewaySettings;
      final serverResult = await _statusServer.start();
      if (!serverResult.running || serverResult.port == null) {
        if (!mounted) {
          return;
        }
        setState(() {
          _serviceStatus = const ToolbarServiceStatus.failed();
        });
        _showFeedback('$feedbackLabel gateway failed');
        stderr.writeln(
            'Failed to start $feedbackLabel gateway: ${serverResult.error}');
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
        _toolbarState = _toolbarState.selectModel(provider);
        _serviceStatus = ToolbarServiceStatus.running(port: serverResult.port!);
        _selectedGatewayModel = gatewaySettings.selectedModel;
      });
      _showFeedback('$feedbackLabel gateway ready.');
      await _restartCodexAfterApply();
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
      body: Center(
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
          onSelectGlm: () => _applyModelGatewayProfile(
            ActiveModel.glm,
            providerLabel: 'GLM',
            title: 'GLM provider',
            subtitle: 'Edit Codex Zhipu GLM endpoint',
            feedbackLabel: 'GLM',
          ),
          onShowGlmModels: () {
            unawaited(_toggleModelMenu(ActiveModel.glm));
          },
          onSelectQwen: () => _applyModelGatewayProfile(
            ActiveModel.qwen,
            providerLabel: 'QWEN',
            title: 'Qwen provider',
            subtitle: 'Edit Codex Qwen endpoint',
            feedbackLabel: 'Qwen',
          ),
          onShowQwenModels: () {
            unawaited(_toggleModelMenu(ActiveModel.qwen));
          },
          onSelectGatewayModel: _selectGatewayModel,
          onToggleHosts: _toggleHosts,
          onToggleProviderAutoSync: () {
            unawaited(_toggleProviderAutoSync());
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
          feedbackMessage: _feedbackMessage,
          status: _serviceStatus,
          gatewayLogText: _gatewayLogText,
          logsVisible: _logsVisible,
          providerStatusVisible: _providerStatusVisible,
          providerStatusLoading: _providerStatusLoading,
          providerStatus: _providerStatus,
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

class GatewayLogReader {
  const GatewayLogReader({
    this.path,
    this.maxLines = 240,
  });

  final String? path;
  final int maxLines;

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

  Future<void> clear() async {
    final file = File(path ?? ModelGatewayServer.defaultLogPath);
    await file.parent.create(recursive: true);
    await file.writeAsString('');
  }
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
    this.onShowProviderStatus = _ignoreTap,
    this.providerSyncTooltip = 'Auto sync on',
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
  final VoidCallback onShowProviderStatus;
  final VoidCallback onToggleLogs;
  final VoidCallback onExit;
  final String hostsTooltip;
  final String providerSyncTooltip;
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
  final void Function(String email, String password)? onCompanyLogin;
  final VoidCallback? onRefreshCompanyAccounts;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ToolbarMetrics.canvasWidth,
      height: ToolbarMetrics.canvasHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: [
          Positioned(
            top: ToolbarMetrics.statusTopInset,
            child: Container(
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
                    selected: state.activeSelection == ActiveSelection.personal,
                    palette: palette,
                    paths: LucideIcons.user,
                    onPressed: onSelectPersonal,
                  ),
                  const SizedBox(height: ToolbarMetrics.itemGap),
                  ToolbarIconButton(
                    tooltip: 'Company GPT',
                    selected: state.activeSelection == ActiveSelection.company,
                    palette: palette,
                    paths: LucideIcons.building2,
                    onPressed: onSelectCompany,
                    onSecondaryTap: onShowCompanyAccounts,
                  ),
                  const SizedBox(height: ToolbarMetrics.itemGap),
                  ToolbarIconButton(
                    tooltip: 'DeepSeek',
                    selected: state.activeSelection == ActiveSelection.deepSeek,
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
                    tooltip: 'Gateway log',
                    selected: logsVisible,
                    palette: palette,
                    paths: LucideIcons.fileText,
                    onPressed: onToggleLogs,
                  ),
                  const SizedBox(height: ToolbarMetrics.itemGap),
                  ToolbarIconButton(
                    tooltip: 'Exit',
                    palette: palette,
                    paths: LucideIcons.x,
                    onPressed: onExit,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            child: SizedBox(
              width: ToolbarMetrics.canvasWidth,
              height: ToolbarMetrics.statusTooltipHeight,
              child: ServiceStatusDot(
                status: status,
                palette: palette,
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
            child: GatewayLogPanel(
              visible: logsVisible,
              text: gatewayLogText,
              palette: palette,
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
          Positioned(
            left: ToolbarMetrics.logPanelLeft,
            top: _companyPanelTop(),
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
        ],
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
    final textColor = light ? const Color(0xff203a37) : const Color(0xffeeeeee);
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

class _CompanyInput extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        cursorColor: const Color(0xffffd36a),
        style: TextStyle(
          color: palette.tooltipText,
          fontSize: 11,
          fontWeight: FontWeight.w100,
          height: 1,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            color: palette.tooltipText.withValues(alpha: 0.45),
            fontSize: 10,
          ),
          filled: true,
          fillColor: Colors.black.withValues(alpha: 0.12),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(5),
            borderSide: BorderSide(
              color: palette.shellBorder.withValues(alpha: 0.25),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(5),
            borderSide: BorderSide(
              color: palette.shellBorder.withValues(alpha: 0.25),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(5),
            borderSide: const BorderSide(color: Color(0xffffd36a), width: 0.8),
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
                ? const Color(0xffe5e7eb)
                : Colors.white.withValues(alpha: 0.06),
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
  bool _lastPointerWasPrimary = true;

  void _handlePointerDown(PointerDownEvent event) {
    _lastPointerWasPrimary = event.buttons == kPrimaryMouseButton;
  }

  void _handleTap() {
    if (!_lastPointerWasPrimary) {
      return;
    }
    widget.onPressed();
  }

  void _handleSecondaryTap() {
    _lastPointerWasPrimary = false;
    widget.onSecondaryTap?.call();
  }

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
      child: Listener(
        onPointerDown: _handlePointerDown,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          onSecondaryTap:
              widget.onSecondaryTap == null ? null : _handleSecondaryTap,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                width: ToolbarMetrics.buttonSize,
                height: ToolbarMetrics.buttonSize,
                transform:
                    Matrix4.translationValues(_hovering ? -0.4 : 0, 0, 0),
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
                        offset:
                            _hovering ? Offset.zero : const Offset(-0.06, 0),
                        duration: const Duration(milliseconds: 110),
                        curve: Curves.easeOutCubic,
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: ToolbarMetrics.tooltipHeight,
                            maxWidth: ToolbarMetrics.tooltipMaxWidth,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 7),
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
