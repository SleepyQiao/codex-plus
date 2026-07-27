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
    final withoutCatalog = _removeTopLevelKey(content, 'model_catalog_json');
    if (!_hasAnyProviderConfig(withoutCatalog)) {
      return _normalizeBlankLines(withoutCatalog);
    }
    final withPersonalModel =
        _setTopLevelString(withoutCatalog, 'model', 'gpt-5.5');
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
          _setTopLevelString(content, 'model', 'gpt-5.5'),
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
    var updated = _setTopLevelString(content, 'model', settings.selectedModel);
    if (modelCatalogPath != null && modelCatalogPath.trim().isNotEmpty) {
      updated = _setTopLevelString(
        updated,
        'model_catalog_json',
        modelCatalogPath,
      );
    } else {
      updated = _removeTopLevelKey(updated, 'model_catalog_json');
    }
    return _normalizeBlankLines(
      _insertProviderBlock(
        _removeModelProviderConfig(
          updated,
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
    final withoutCatalog = _removeTopLevelKey(content, 'model_catalog_json');
    final withoutProvider =
        _removeTopLevelKey(withoutCatalog, 'model_provider');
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

  static String _removeTopLevelKey(String content, String key) {
    final lines = content.split(RegExp(r'\r?\n'));
    var inTable = false;
    final kept = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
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

class ModelCatalogFiles {
  ModelCatalogFiles({required String configPath})
      : catalogPath = _joinPath(
          File(configPath).parent.path,
          'followcodex-model-catalog.json',
        ),
        cachePath = _joinPath(
          File(configPath).parent.path,
          'models_cache.json',
        );

  final String catalogPath;
  final String cachePath;

  Future<void> write(ModelGatewaySettings settings) async {
    final availableModels = settings.availableModels;
    final models = [
      for (var index = 0; index < availableModels.length; index += 1)
        _entry(settings, availableModels[index], index),
    ];
    final catalog = <String, Object?>{
      'models': models,
    };
    final cache = <String, Object?>{
      'fetched_at': DateTime.now().toUtc().toIso8601String(),
      'etag': 'W/"followcodex-model-catalog"',
      'client_version': 'followcodex',
      'models': models,
    };
    await _writeJson(catalogPath, catalog);
    await _writeJson(cachePath, cache);
  }

  Future<void> clearManagedFiles() async {
    await _deleteIfExists(catalogPath);
    final cache = File(cachePath);
    if (!await cache.exists()) {
      return;
    }
    try {
      final decoded = jsonDecode(await cache.readAsString());
      if (decoded is Map && decoded['client_version'] == 'followcodex') {
        await cache.delete();
      }
    } catch (_) {}
  }

  Map<String, Object?> _entry(
    ModelGatewaySettings settings,
    String model,
    int index,
  ) {
    return <String, Object?>{
      'slug': model,
      'display_name': _displayName(model),
      'description': '$model via FollowCodex',
      'default_reasoning_level': _defaultReasoningLevel(model),
      'supported_reasoning_levels': <Object?>[
        <String, Object?>{
          'effort': 'low',
          'description': 'Fast responses with lighter reasoning',
        },
        <String, Object?>{
          'effort': 'medium',
          'description':
              'Balances speed and reasoning depth for everyday tasks',
        },
        <String, Object?>{
          'effort': 'high',
          'description': 'Greater reasoning depth for complex problems',
        },
        <String, Object?>{
          'effort': 'xhigh',
          'description': 'Extra high reasoning depth for complex problems',
        },
      ],
      'shell_type': 'shell_command',
      'visibility': 'list',
      'supported_in_api': true,
      'priority': 900 + index,
      'additional_speed_tiers': model.toLowerCase().contains('flash')
          ? <Object?>['fast']
          : <Object?>[],
      'service_tiers': <Object?>[],
      'availability_nux': null,
      'upgrade': null,
      'base_instructions': '',
      'model_messages': <String, Object?>{
        'instructions_template': '',
        'instructions_variables': <String, Object?>{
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
      'truncation_policy': <String, Object?>{
        'mode': 'tokens',
        'limit': 10000,
      },
      'supports_parallel_tool_calls': true,
      'supports_image_detail_original': true,
      'context_window': 1048576,
      'max_context_window': 1048576,
      'effective_context_window_percent': 95,
      'experimental_supported_tools': <Object?>[],
      'input_modalities': <Object?>['text', 'image'],
      'supports_search_tool': true,
      'model_provider': settings.providerName,
      'model_id': model,
    };
  }

  String _defaultReasoningLevel(String model) {
    return model.toLowerCase().contains('pro') ? 'high' : 'medium';
  }

  String _displayName(String model) {
    return model
        .split(RegExp(r'[-_.]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part.length <= 3
            ? part.toUpperCase()
            : '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  Future<void> _writeJson(String path, Map<String, Object?> value) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(value));
  }

  Future<void> _deleteIfExists(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  static String _joinPath(String parent, String child) {
    return '$parent${Platform.pathSeparator}$child';
  }
}

class CodexProfileRepository {
  CodexProfileRepository({
    String? configPath,
    String? backupRoot,
  })  : configPath = configPath ??
            CodexThemeReader.resolveDefaultConfigPath(Platform.environment),
        backupRoot = backupRoot ??
            _defaultBackupRoot(
              CodexThemeReader.resolveDefaultConfigPath(Platform.environment),
            );

  final String configPath;
  final String backupRoot;

  ModelCatalogFiles get _modelCatalogFiles =>
      ModelCatalogFiles(configPath: configPath);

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
    await File(configPath)
        .writeAsString(CodexProfileConfig.toPersonal(content));
    await _modelCatalogFiles.clearManagedFiles();
  }

  Future<void> applyCompany(CompanyProviderSettings settings) async {
    final content = await _readConfig();
    await _backup(content);
    await File(configPath).writeAsString(
      CodexProfileConfig.toCompany(content, settings),
    );
    await _modelCatalogFiles.clearManagedFiles();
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
    final content = await _readConfig();
    await _backup(content);
    final catalogFiles = _modelCatalogFiles;
    await catalogFiles.write(settings);
    await File(configPath).writeAsString(
      CodexProfileConfig.toModelGateway(
        content,
        settings,
        gatewayBaseUrl: gatewayBaseUrl,
        modelCatalogPath: catalogFiles.catalogPath,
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
    final backupDir = Directory(_joinPath(backupRoot, timestamp));
    await backupDir.create(recursive: true);
    await File(_joinPath(backupDir.path, 'config.toml')).writeAsString(content);
  }

  static String _defaultBackupRoot(String configPath) {
    return _joinPath(File(configPath).parent.path, 'switch-backups');
  }

  static String _joinPath(String parent, String child) {
    return '$parent${Platform.pathSeparator}$child';
  }
}

class ModelGatewaySettingsStore {
  ModelGatewaySettingsStore({String? configPath})
      : configPath = configPath ??
            '${File(CodexThemeReader.resolveDefaultConfigPath(Platform.environment)).parent.path}${Platform.pathSeparator}model-gateway.json';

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
            '${File(CodexThemeReader.resolveDefaultConfigPath(Platform.environment)).parent.path}${Platform.pathSeparator}deepseek-gateway.json';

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
