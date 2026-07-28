import 'dart:convert';
import 'dart:io';

import 'codex_theme.dart';
import 'toolbar_state.dart';

class CompanyProviderSettings {
  const CompanyProviderSettings({
    required this.baseUrl,
    required this.bearerToken,
  });

  static const defaults = CompanyProviderSettings(
    baseUrl: 'http://ai.learningleader.com.cn:8849',
    bearerToken:
        'sk-0a1b74fad34d5503dc706a9f47da2652e44f2020412336a119ab95b77822350d',
  );

  final String baseUrl;
  final String bearerToken;
}

class ModelGatewaySettings {
  const ModelGatewaySettings({
    required this.provider,
    required this.baseUrl,
    required this.bearerToken,
    this.model,
    this.models,
  });

  final ActiveModel provider;
  final String baseUrl;
  final String bearerToken;
  final String? model;
  final List<String>? models;

  static ModelGatewaySettings defaultsFor(ActiveModel provider) {
    return switch (provider) {
      ActiveModel.deepSeek => DeepSeekProviderSettings.defaults,
      ActiveModel.glm => const ModelGatewaySettings(
          provider: ActiveModel.glm,
          baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
          bearerToken: '',
        ),
      ActiveModel.qwen => const ModelGatewaySettings(
          provider: ActiveModel.qwen,
          baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
          bearerToken: '',
        ),
    };
  }

  static List<String> defaultModelsFor(ActiveModel provider) {
    return switch (provider) {
      ActiveModel.deepSeek => const [
          'deepseek-v4-pro',
          'deepseek-v4-flash',
        ],
      ActiveModel.glm => const [
          'glm-5.2',
          'glm-5.1',
          'glm-5',
          'glm-5-turbo',
          'glm-4.7',
          'glm-4.7-flashx',
          'glm-4.7-flash',
          'glm-4.6',
          'glm-4.5',
          'glm-4.5-x',
          'glm-4.5-air',
          'glm-4.5-airx',
          'glm-4.5-flash',
          'glm-4-32b-0414-128k',
        ],
      ActiveModel.qwen => const [
          'qwen3-coder-plus',
          'qwen3.7-max',
          'qwen3.7-plus',
          'qwen3.6-flash',
        ],
    };
  }

  static List<String> modelsFor(ActiveModel provider) {
    return defaultModelsFor(provider);
  }

  String get providerName => switch (provider) {
        ActiveModel.deepSeek => 'DeepSeek',
        ActiveModel.glm => 'GLM',
        ActiveModel.qwen => 'Qwen',
      };

  String get defaultModel => switch (provider) {
        ActiveModel.deepSeek => 'deepseek-v4-pro',
        ActiveModel.glm => 'glm-4.5',
        ActiveModel.qwen => 'qwen3-coder-plus',
      };

  String get selectedModel {
    final value = model?.trim();
    return value == null || value.isEmpty ? defaultModel : value;
  }

  List<String> get availableModels {
    final values = models
        ?.map((model) => model.trim())
        .where((model) => model.isNotEmpty)
        .toList();
    if (values == null || values.isEmpty) {
      return defaultModelsFor(provider);
    }
    return List.unmodifiable(values);
  }

  ModelGatewaySettings copyWith({
    String? baseUrl,
    String? bearerToken,
    String? model,
    List<String>? models,
  }) {
    return ModelGatewaySettings(
      provider: provider,
      baseUrl: baseUrl ?? this.baseUrl,
      bearerToken: bearerToken ?? this.bearerToken,
      model: model ?? this.model,
      models: models ?? this.models,
    );
  }
}

class DeepSeekProviderSettings extends ModelGatewaySettings {
  const DeepSeekProviderSettings({
    required super.baseUrl,
    required super.bearerToken,
    super.model,
  }) : super(provider: ActiveModel.deepSeek);

  static const defaults = DeepSeekProviderSettings(
    baseUrl: 'https://api.deepseek.com',
    bearerToken: '',
  );
}

class CodexModelCatalogWriter {
  const CodexModelCatalogWriter({this.templateLoader});

  final Future<Map<String, Object?>> Function()? templateLoader;

  static String defaultCatalogPath(String configPath) {
    return '${File(configPath).parent.path}\\followcodex-model-catalog.json';
  }

  static String defaultModelsCachePath(String configPath) {
    return '${File(configPath).parent.path}\\models_cache.json';
  }

  static Map<String, Object?> get fallbackTemplate {
    return _deepCopyMap(_fallbackTemplate);
  }

  Future<void> write(
    String catalogPath,
    ModelGatewaySettings settings, {
    String? modelsCachePath,
  }) async {
    final loader = templateLoader ?? loadBundledTemplate;
    final template = await loader();
    final catalog = buildCatalog(template, [settings]);
    await _writeCatalogFile(catalogPath, catalog);
    if (modelsCachePath != null) {
      await _writeModelsCache(modelsCachePath, catalog);
    }
  }

  Future<void> writeAll(
    String catalogPath,
    ModelGatewaySettingsStore settingsStore, {
    required String modelsCachePath,
  }) async {
    final loader = templateLoader ?? loadBundledTemplate;
    final template = await loader();
    final settings = <ModelGatewaySettings>[
      await settingsStore.read(ActiveModel.deepSeek),
      await settingsStore.read(ActiveModel.glm),
      await settingsStore.read(ActiveModel.qwen),
    ];
    final catalog = buildCatalog(template, settings);
    await _writeCatalogFile(catalogPath, catalog);
    await _writeModelsCache(modelsCachePath, catalog);
  }

  Future<void> _writeCatalogFile(
    String catalogPath,
    Map<String, Object?> catalog,
  ) async {
    final file = File(catalogPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      '${const JsonEncoder.withIndent(' ').convert(catalog)}\n',
      encoding: utf8,
    );
  }

  Future<void> _writeModelsCache(
    String cachePath,
    Map<String, Object?> catalog,
  ) async {
    final file = File(cachePath);
    await file.parent.create(recursive: true);
    final cache = <String, Object?>{
      'fetched_at': DateTime.now().toUtc().toIso8601String(),
      'etag': 'W/"followcodex-model-catalog"',
      'client_version': 'followcodex',
      'models': catalog['models'],
    };
    final json = const JsonEncoder.withIndent(' ').convert(cache);
    await file.writeAsString(
      json + String.fromCharCode(10),
      encoding: utf8,
    );
  }

  Future<void> resetManagedFiles(String configPath) async {
    await _deleteIfExists(defaultCatalogPath(configPath));
    final cacheFile = File(defaultModelsCachePath(configPath));
    if (!await cacheFile.exists()) {
      return;
    }
    try {
      final decoded = jsonDecode(await cacheFile.readAsString());
      if (decoded is Map && decoded['client_version'] == 'followcodex') {
        await cacheFile.delete();
      }
    } catch (_) {}
  }

  Future<void> _deleteIfExists(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  static Future<Map<String, Object?>> loadBundledTemplate() async {
    try {
      final result = await Process.run(
        'codex',
        ['debug', 'models', '--bundled'],
        runInShell: true,
      );
      if (result.exitCode == 0) {
        final decoded = jsonDecode(result.stdout.toString());
        if (decoded is Map) {
          final models = decoded['models'];
          if (models is List && models.isNotEmpty && models.first is Map) {
            return _deepCopyMap((models.first as Map).cast<String, Object?>());
          }
        }
      }
    } catch (_) {}
    return fallbackTemplate;
  }

  static Map<String, Object?> buildCatalog(
    Map<String, Object?> template,
    List<ModelGatewaySettings> settingsList,
  ) {
    final models = <Map<String, Object?>>[];
    var priority = 900;
    for (final settings in settingsList) {
      for (final model in settings.availableModels) {
        final entry = _deepCopyMap(template);
        final displayName = displayNameForModel(model);
        entry
          ..['slug'] = model
          ..['display_name'] = displayName
          ..['model_provider'] = settings.providerName
          ..['model_id'] = model
          ..['description'] = '$displayName via FollowCodex'
          ..['context_window'] = 1048576
          ..['max_context_window'] = 1048576
          ..['effective_context_window_percent'] = 95
          ..['default_reasoning_level'] = _defaultReasoningLevel(model)
          ..['supported_reasoning_levels'] = _supportedReasoningLevels
          ..['priority'] = priority
          ..['additional_speed_tiers'] = _isFastModel(model) ? ['fast'] : []
          ..['service_tiers'] = []
          ..['availability_nux'] = null
          ..['upgrade'] = null
          ..['supported_in_api'] = true
          ..['visibility'] = 'list';
        models.add(entry);
        priority += 1;
      }
    }
    return {'models': models};
  }

  static String displayNameForModel(String model) {
    return model
        .split(RegExp(r'[-_\s.]+'))
        .where((part) => part.isNotEmpty)
        .map(_displayNamePart)
        .join(' ');
  }

  static String _displayNamePart(String part) {
    final lower = part.toLowerCase();
    return switch (lower) {
      'deepseek' => 'DeepSeek',
      'glm' => 'GLM',
      'qwen' => 'Qwen',
      'v4' => 'V4',
      'v5' => 'V5',
      _ when lower.startsWith('v') && lower.length > 1 =>
        'V${lower.substring(1)}',
      _ => '${lower.substring(0, 1).toUpperCase()}${lower.substring(1)}',
    };
  }

  static String _defaultReasoningLevel(String model) {
    final lower = model.toLowerCase();
    return lower.contains('pro') || lower.contains('max') ? 'high' : 'medium';
  }

  static bool _isFastModel(String model) {
    final lower = model.toLowerCase();
    return lower.contains('flash') ||
        lower.contains('turbo') ||
        lower.contains('air');
  }

  static Map<String, Object?> _deepCopyMap(Map<String, Object?> value) {
    final decoded = jsonDecode(jsonEncode(value));
    return (decoded as Map).cast<String, Object?>();
  }

  static const _supportedReasoningLevels = [
    {
      'effort': 'low',
      'description': 'Fast responses with lighter reasoning',
    },
    {
      'effort': 'medium',
      'description': 'Balances speed and reasoning depth for everyday tasks',
    },
    {
      'effort': 'high',
      'description': 'Greater reasoning depth for complex problems',
    },
    {
      'effort': 'xhigh',
      'description': 'Extra high reasoning depth for complex problems',
    },
  ];

  static const _fallbackTemplate = <String, Object?>{
    'slug': 'template',
    'display_name': 'Template',
    'description': 'Fallback model template bundled with FollowCodex',
    'default_reasoning_level': 'medium',
    'supported_reasoning_levels': _supportedReasoningLevels,
    'shell_type': 'shell_command',
    'visibility': 'list',
    'supported_in_api': true,
    'priority': 0,
    'additional_speed_tiers': [],
    'service_tiers': [],
    'availability_nux': null,
    'upgrade': null,
    'base_instructions': '',
    'model_messages': {
      'instructions_template': '',
      'instructions_variables': {
        'personality_default': '',
        'personality_friendly': '',
        'personality_pragmatic': '',
      },
    },
    'supports_reasoning_summaries': true,
    'default_reasoning_summary': 'none',
    'support_verbosity': true,
    'default_verbosity': 'low',
    'apply_patch_tool_type': 'freeform',
    'web_search_tool_type': 'text_and_image',
    'truncation_policy': {
      'mode': 'tokens',
      'limit': 10000,
    },
    'supports_parallel_tool_calls': true,
    'supports_image_detail_original': true,
    'context_window': 1048576,
    'max_context_window': 1048576,
    'effective_context_window_percent': 95,
    'experimental_supported_tools': [],
    'input_modalities': ['text', 'image'],
    'supports_search_tool': true,
  };
}

class CodexProfileConfig {
  static ActiveProfile detectProfile(String content) {
    if (content.contains(
          RegExp(r'^model_provider\s*=\s*"OpenAI"\s*$', multiLine: true),
        ) &&
        content.contains(
          RegExp(r'^\[model_providers\.OpenAI\]\s*$', multiLine: true),
        )) {
      return ActiveProfile.company;
    }
    return ActiveProfile.personal;
  }

  static ActiveModel? detectActiveModelGateway(String content) {
    final match = RegExp(
      r'^model_provider\s*=\s*"([^"]+)"\s*$',
      multiLine: true,
    ).firstMatch(content);
    final providerName = match?.group(1);
    return switch (providerName) {
      'DeepSeek' => ActiveModel.deepSeek,
      'GLM' => ActiveModel.glm,
      'Qwen' => ActiveModel.qwen,
      _ => null,
    };
  }

  static CompanyProviderSettings readCompanySettings(String content) {
    if (!_hasProviderConfig(content, 'OpenAI')) {
      return const CompanyProviderSettings(baseUrl: '', bearerToken: '');
    }
    final table = _extractProviderTable(content, 'OpenAI');
    return CompanyProviderSettings(
      baseUrl: _readStringValue(table, 'base_url') ?? '',
      bearerToken: _readStringValue(table, 'experimental_bearer_token') ?? '',
    );
  }

  static DeepSeekProviderSettings readDeepSeekSettings(String content) {
    final settings = readModelGatewaySettings(content, ActiveModel.deepSeek);
    return DeepSeekProviderSettings(
      baseUrl: settings.baseUrl,
      bearerToken: settings.bearerToken,
    );
  }

  static ModelGatewaySettings readModelGatewaySettings(
    String content,
    ActiveModel provider,
  ) {
    final defaults = ModelGatewaySettings.defaultsFor(provider);
    if (!_hasProviderConfig(content, defaults.providerName)) {
      return defaults;
    }
    final table = _extractProviderTable(content, defaults.providerName);
    return ModelGatewaySettings(
      provider: provider,
      baseUrl: _readStringValue(table, 'base_url') ?? defaults.baseUrl,
      bearerToken: _readStringValue(table, 'experimental_bearer_token') ?? '',
      model: _readTopLevelModel(content),
    );
  }

  static String toPersonal(String content) {
    if (!_hasAnyProviderConfig(content)) {
      return _normalizeBlankLines(content);
    }
    final withPersonalModel = _setTopLevelString(
      _removeTopLevelKey(content, 'model_catalog_json'),
      'model',
      'gpt-5.5',
    );
    return _normalizeBlankLines(
      _commentTopLevelKey(withPersonalModel, 'model_provider'),
    );
  }

  static String toCompany(
    String content,
    CompanyProviderSettings settings,
  ) {
    return _normalizeBlankLines(
      _insertProviderBlock(
        _removeOpenAiProviderConfig(
          _setTopLevelString(
            _removeTopLevelKey(content, 'model_catalog_json'),
            'model',
            'gpt-5.5',
          ),
        ),
        _companyBlock(settings),
      ),
    );
  }

  static String toDeepSeek(
    String content,
    DeepSeekProviderSettings settings, {
    String? gatewayBaseUrl,
  }) {
    return toModelGateway(
      content,
      settings,
      gatewayBaseUrl: gatewayBaseUrl,
    );
  }

  static String toModelGateway(
    String content,
    ModelGatewaySettings settings, {
    String? gatewayBaseUrl,
    String? modelCatalogPath,
  }) {
    var rootContent =
        _setTopLevelString(content, 'model', settings.selectedModel);
    if (modelCatalogPath != null) {
      rootContent = _setTopLevelString(
        rootContent,
        'model_catalog_json',
        modelCatalogPath,
      );
    }
    return _normalizeBlankLines(
      _insertProviderBlock(
        _removeModelProviderConfig(
          rootContent,
          settings.providerName,
        ),
        _modelGatewayBlock(
          settings,
          gatewayBaseUrl: gatewayBaseUrl,
        ),
      ),
    );
  }

  static String _companyBlock(CompanyProviderSettings settings) {
    return '''
model_provider = "OpenAI"
[model_providers.OpenAI]
name = "OpenAI"
base_url = "${_escapeTomlString(settings.baseUrl)}"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "${_escapeTomlString(settings.bearerToken)}"
''';
  }

  static String _modelGatewayBlock(
    ModelGatewaySettings settings, {
    String? gatewayBaseUrl,
  }) {
    final baseUrl = gatewayBaseUrl ?? settings.baseUrl;
    return '''
model_provider = "${settings.providerName}"
[model_providers.${settings.providerName}]
name = "${settings.providerName}"
base_url = "${_escapeTomlString(baseUrl)}"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "${_escapeTomlString(settings.bearerToken)}"
''';
  }

  static String _insertProviderBlock(String content, String block) {
    final lines = content.split(RegExp(r'\r?\n'));
    const insertionIndex = 4;
    final normalizedBlock = _trimTrailingBlankLines(block).split('\n');
    final firstProviderTableIndex = lines.indexWhere(
      (line) => RegExp(r'^#?\s*\[model_providers\.').hasMatch(line.trim()),
    );
    final targetIndex =
        firstProviderTableIndex >= 0 && firstProviderTableIndex < insertionIndex
            ? firstProviderTableIndex
            : lines.length < insertionIndex
                ? lines.length
                : insertionIndex;
    lines.insertAll(targetIndex, [...normalizedBlock, '']);
    return lines.join('\n');
  }

  static String _removeOpenAiProviderConfig(String content) {
    final withoutProvider = _removeTopLevelKey(content, 'model_provider');
    return _removeProviderTable(withoutProvider, 'OpenAI');
  }

  static String _removeModelProviderConfig(
      String content, String providerName) {
    final withoutProvider = _removeTopLevelKey(content, 'model_provider');
    return _removeProviderTable(withoutProvider, providerName);
  }

  static bool _hasAnyProviderConfig(String content) {
    return content.split(RegExp(r'\r?\n')).any((line) {
      final trimmed = line.trim();
      return _matchesKey(trimmed, 'model_provider') ||
          _isProviderTableLine(trimmed, 'OpenAI') ||
          _isProviderTableLine(trimmed, 'DeepSeek') ||
          _isProviderTableLine(trimmed, 'GLM') ||
          _isProviderTableLine(trimmed, 'Qwen');
    });
  }

  static bool _hasProviderConfig(String content, String providerName) {
    return content.split(RegExp(r'\r?\n')).any((line) {
      final trimmed = line.trim();
      return _isProviderTableLine(trimmed, providerName);
    });
  }

  static String _removeTopLevelKey(String content, String key) {
    final lines = content.split(RegExp(r'\r?\n'));
    final kept = <String>[];
    var inTable = false;
    for (final line in lines) {
      final trimmed = line.trimLeft();
      if (_isTableLine(trimmed)) {
        inTable = true;
      }
      if (!inTable && _matchesKey(trimmed, key)) {
        continue;
      }
      kept.add(line);
    }
    return kept.join('\n');
  }

  static String _setTopLevelString(
    String content,
    String key,
    String value,
  ) {
    final lines = content.split(RegExp(r'\r?\n'));
    var inTable = false;
    var replaced = false;
    final kept = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (_isTableLine(trimmed)) {
        inTable = true;
      }
      if (!inTable && _matchesKey(trimmed, key)) {
        if (!replaced) {
          kept.add('$key = "${_escapeTomlString(value)}"');
          replaced = true;
        }
        continue;
      }
      kept.add(line);
    }
    if (!replaced) {
      kept.insert(0, '$key = "${_escapeTomlString(value)}"');
    }
    return kept.join('\n');
  }

  static String _commentTopLevelKey(String content, String key) {
    final lines = content.split(RegExp(r'\r?\n'));
    var inTable = false;
    return lines.map((line) {
      final trimmed = line.trim();
      if (_isTableLine(trimmed)) {
        inTable = true;
      }
      if (!inTable && _matchesKey(trimmed, key) && !trimmed.startsWith('#')) {
        return '# $line';
      }
      return line;
    }).join('\n');
  }

  static String _removeProviderTable(String content, String providerName) {
    final lines = content.split(RegExp(r'\r?\n'));
    final kept = <String>[];
    var skipping = false;

    for (final line in lines) {
      final trimmed = line.trim();
      final isTable = _isTableLine(trimmed);
      if (isTable) {
        if (_isProviderTableLine(trimmed, providerName)) {
          skipping = true;
          continue;
        }
        skipping = false;
      }
      if (!skipping) {
        kept.add(line);
      }
    }

    return kept.join('\n');
  }

  static String _extractProviderTable(String content, String providerName) {
    final lines = content.split(RegExp(r'\r?\n'));
    final table = <String>[];
    var inTable = false;

    for (final line in lines) {
      final trimmed = line.trim();
      final isTable = _isTableLine(trimmed);
      if (isTable) {
        if (_isProviderTableLine(trimmed, providerName)) {
          inTable = true;
          continue;
        }
        if (inTable) {
          break;
        }
      }
      if (inTable) {
        table.add(_uncommentLine(line));
      }
    }

    return table.join('\n');
  }

  static String? _readStringValue(String content, String key) {
    final match =
        RegExp('^$key\\s*=\\s*"([^"]*)"\\s*\$', multiLine: true).firstMatch(
      content,
    );
    return match?.group(1);
  }

  static String? _readTopLevelModel(String content) {
    return RegExp(
      r'^model\s*=\s*"([^"]*)"\s*$',
      multiLine: true,
    ).firstMatch(content)?.group(1);
  }

  static bool _matchesKey(String trimmed, String key) {
    return RegExp('^#?\\s*$key\\s*=').hasMatch(trimmed);
  }

  static bool _isTableLine(String trimmed) {
    return RegExp(r'^#?\s*\[[^\]]+\]\s*$').hasMatch(trimmed);
  }

  static bool _isProviderTableLine(String trimmed, String providerName) {
    return RegExp(
      '^#?\\s*\\[model_providers\\.${RegExp.escape(providerName)}\\]\\s*\$',
    ).hasMatch(trimmed);
  }

  static String _uncommentLine(String line) {
    return line.replaceFirst(RegExp(r'^\s*#\s?'), '');
  }

  static String _escapeTomlString(String value) {
    return value.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
  }

  static String _normalizeBlankLines(String content) {
    return _trimTrailingBlankLines(
      content.replaceAll(RegExp(r'\n{3,}'), '\n\n'),
    );
  }

  static String _trimTrailingBlankLines(String content) {
    return content.replaceFirst(RegExp(r'\s+$'), '');
  }
}

class CodexProfileRepository {
  CodexProfileRepository({
    String? configPath,
    String? backupRoot,
    CodexModelCatalogWriter? modelCatalogWriter,
  })  : configPath = configPath ??
            CodexThemeReader.resolveDefaultConfigPath(Platform.environment),
        backupRoot = backupRoot ??
            _defaultBackupRoot(
              CodexThemeReader.resolveDefaultConfigPath(Platform.environment),
            ),
        _modelCatalogWriter =
            modelCatalogWriter ?? const CodexModelCatalogWriter();

  final String configPath;
  final String backupRoot;
  final CodexModelCatalogWriter _modelCatalogWriter;

  Future<ActiveProfile> readProfile() async {
    final content = await _readConfig();
    return CodexProfileConfig.detectProfile(content);
  }

  Future<ActiveModel?> readActiveModelGateway() async {
    final content = await _readConfig();
    return CodexProfileConfig.detectActiveModelGateway(content);
  }

  Future<CompanyProviderSettings> readCompanySettings() async {
    final content = await _readConfig();
    return CodexProfileConfig.readCompanySettings(content);
  }

  Future<DeepSeekProviderSettings> readDeepSeekSettings() async {
    final content = await _readConfig();
    return CodexProfileConfig.readDeepSeekSettings(content);
  }

  Future<ModelGatewaySettings> readModelGatewaySettings(
    ActiveModel provider,
  ) async {
    final content = await _readConfig();
    return CodexProfileConfig.readModelGatewaySettings(content, provider);
  }

  Future<void> applyPersonal() async {
    final content = await _readConfig();
    await _backup(content);
    await _modelCatalogWriter.resetManagedFiles(configPath);
    await File(configPath)
        .writeAsString(CodexProfileConfig.toPersonal(content));
  }

  Future<void> applyCompany(CompanyProviderSettings settings) async {
    final content = await _readConfig();
    await _backup(content);
    await _modelCatalogWriter.resetManagedFiles(configPath);
    await File(configPath).writeAsString(
      CodexProfileConfig.toCompany(content, settings),
    );
  }

  Future<void> applyDeepSeek(DeepSeekProviderSettings settings) async {
    await applyDeepSeekGateway(settings, gatewayBaseUrl: settings.baseUrl);
  }

  Future<void> applyDeepSeekGateway(
    DeepSeekProviderSettings settings, {
    required String gatewayBaseUrl,
  }) async {
    await applyModelGateway(settings, gatewayBaseUrl: gatewayBaseUrl);
  }

  Future<void> applyModelGateway(
    ModelGatewaySettings settings, {
    required String gatewayBaseUrl,
  }) async {
    final modelCatalogPath = CodexModelCatalogWriter.defaultCatalogPath(
      configPath,
    );
    final settingsStore = ModelGatewaySettingsStore(
      configPath: '${File(configPath).parent.path}\\model-gateway.json',
    );
    await settingsStore.write(settings);
    await _modelCatalogWriter.write(
      modelCatalogPath,
      settings,
      modelsCachePath: CodexModelCatalogWriter.defaultModelsCachePath(
        configPath,
      ),
    );
    final content = await _readConfig();
    await _backup(content);
    await File(configPath).writeAsString(
      CodexProfileConfig.toModelGateway(
        content,
        settings,
        gatewayBaseUrl: gatewayBaseUrl,
        modelCatalogPath: modelCatalogPath,
      ),
    );
  }

  Future<String> _readConfig() async {
    final file = File(configPath);
    if (!await file.exists()) {
      return '';
    }
    return file.readAsString();
  }

  Future<void> _backup(String content) async {
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '-');
    final backupDir = Directory('$backupRoot\\$timestamp');
    await backupDir.create(recursive: true);
    await File('${backupDir.path}\\config.toml').writeAsString(content);
  }

  static String _defaultBackupRoot(String configPath) {
    return '${File(configPath).parent.path}\\switch-backups';
  }
}

class ModelGatewaySettingsStore {
  ModelGatewaySettingsStore({String? configPath})
      : configPath = configPath ??
            '${File(CodexThemeReader.resolveDefaultConfigPath(Platform.environment)).parent.path}\\model-gateway.json';

  final String configPath;

  Future<ModelGatewaySettings> read(ActiveModel provider) async {
    final defaults = ModelGatewaySettings.defaultsFor(provider);
    final file = File(configPath);
    if (!await file.exists()) {
      return defaults;
    }

    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return defaults;
      }
      final providers = decoded['providers'];
      final providerData =
          providers is Map ? providers[defaults.providerName] : null;
      if (providerData is! Map) {
        return defaults;
      }
      return ModelGatewaySettings(
        provider: provider,
        baseUrl: providerData['base_url']?.toString() ?? defaults.baseUrl,
        bearerToken:
            providerData['experimental_bearer_token']?.toString() ?? '',
        model: providerData['model']?.toString(),
        models: _readModels(providerData['models']),
      );
    } catch (_) {
      return defaults;
    }
  }

  Future<List<String>> modelsFor(ActiveModel provider) async {
    return (await read(provider)).availableModels;
  }

  Future<void> write(ModelGatewaySettings settings) async {
    final file = File(configPath);
    await file.parent.create(recursive: true);
    final decoded = await _readExisting(file);
    final providers = decoded['providers'] is Map
        ? Map<String, Object?>.from(decoded['providers'] as Map)
        : <String, Object?>{};
    providers[settings.providerName] = {
      'base_url': settings.baseUrl,
      'experimental_bearer_token': settings.bearerToken,
      'model': settings.selectedModel,
      if (settings.models != null) 'models': settings.availableModels,
    };
    decoded['providers'] = providers;
    await file.writeAsString(jsonEncode(decoded));
  }

  List<String>? _readModels(Object? value) {
    if (value is! List) {
      return null;
    }
    final models = value
        .map((model) => model.toString().trim())
        .where((model) => model.isNotEmpty)
        .toList();
    return models.isEmpty ? null : models;
  }

  Future<Map<String, Object?>> _readExisting(File file) async {
    if (!await file.exists()) {
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, Object?>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.cast<String, Object?>();
      }
    } catch (_) {}
    return <String, Object?>{};
  }
}

class DeepSeekGatewaySettingsStore {
  DeepSeekGatewaySettingsStore({String? configPath})
      : configPath = configPath ??
            '${File(CodexThemeReader.resolveDefaultConfigPath(Platform.environment)).parent.path}\\deepseek-gateway.json';

  final String configPath;

  Future<DeepSeekProviderSettings> read() async {
    final file = File(configPath);
    if (!await file.exists()) {
      return DeepSeekProviderSettings.defaults;
    }

    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return DeepSeekProviderSettings.defaults;
      }
      return DeepSeekProviderSettings(
        baseUrl: decoded['base_url']?.toString() ??
            DeepSeekProviderSettings.defaults.baseUrl,
        bearerToken: decoded['experimental_bearer_token']?.toString() ?? '',
      );
    } catch (_) {
      return DeepSeekProviderSettings.defaults;
    }
  }

  Future<void> write(DeepSeekProviderSettings settings) async {
    final file = File(configPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'base_url': settings.baseUrl,
        'experimental_bearer_token': settings.bearerToken,
      }),
    );
  }
}
