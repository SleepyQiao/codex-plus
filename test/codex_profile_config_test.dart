import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_profile_config.dart';
import 'package:follow_codex/toolbar_state.dart';

void main() {
  test('detects company profile from provider table and model provider', () {
    const content = '''
model = "gpt-5.5"
model_provider = "OpenAI"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "http://example.test"
experimental_bearer_token = "token"
''';

    expect(CodexProfileConfig.detectProfile(content), ActiveProfile.company);
  });

  test('detects personal profile when company provider is missing', () {
    expect(
      CodexProfileConfig.detectProfile('[desktop]\nappearanceTheme = "dark"\n'),
      ActiveProfile.personal,
    );
  });

  test('detects active model gateway provider from config content', () {
    const deepSeekContent = '''
model = "deepseek-v4-pro"
model_provider = "DeepSeek"

[model_providers.DeepSeek]
base_url = "http://127.0.0.1:12345/v1"
''';

    const qwenContent = '''
model = "qwen3-coder-plus"
model_provider = "Qwen"

[model_providers.Qwen]
base_url = "http://127.0.0.1:23456/v1"
''';

    expect(
      CodexProfileConfig.detectActiveModelGateway(deepSeekContent),
      ActiveModel.deepSeek,
    );
    expect(
      CodexProfileConfig.detectActiveModelGateway(qwenContent),
      ActiveModel.qwen,
    );
    expect(
      CodexProfileConfig.detectActiveModelGateway(
        'model_provider = "OpenAI"\n[model_providers.OpenAI]',
      ),
      isNull,
    );
  });

  test('personal config comments only model provider and keeps provider tables',
      () {
    const content = '''
model = "deepseek-v4-pro"
model_provider = "OpenAI"
service_tier = "priority"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "http://ai.learningleader.com.cn:8849"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "secret"

[desktop]
appearanceTheme = "dark"
''';

    final updated = CodexProfileConfig.toPersonal(content);

    expect(updated, contains('model = "gpt-5.5"'));
    expect(updated, contains('# model_provider = "OpenAI"'));
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(
        updated, contains('base_url = "http://ai.learningleader.com.cn:8849"'));
    expect(updated, contains('experimental_bearer_token = "secret"'));
    expect(updated, contains('service_tier = "priority"'));
    expect(updated, contains('[desktop]'));
  });

  test('personal config leaves content unchanged when provider is missing', () {
    const content = '''
line1 = "a"
line2 = "b"
line3 = "c"
line4 = "d"
line5 = "e"
''';

    final updated = CodexProfileConfig.toPersonal(content);

    expect(updated, content.trim());
  });

  test('company config inserts empty provider template on line 5 when missing',
      () {
    const content = '''
line1 = "a"
line2 = "b"
line3 = "c"
line4 = "d"
line5 = "e"
''';

    final updated = CodexProfileConfig.toCompany(
      content,
      const CompanyProviderSettings(baseUrl: '', bearerToken: ''),
    );
    final lines = updated.split('\n');

    expect(lines[4], 'model_provider = "OpenAI"');
    expect(lines[5], '[model_providers.OpenAI]');
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(updated, contains('name = "OpenAI"'));
    expect(updated, contains('base_url = ""'));
    expect(updated, contains('wire_api = "responses"'));
    expect(updated, contains('requires_openai_auth = true'));
    expect(updated, contains('experimental_bearer_token = ""'));
    expect(updated, contains('line5 = "e"'));
  });

  test('company config writes fixed provider fields with user values', () {
    const content = '''
model = "gpt-5.5"
# model_provider = "OpenAI"

# [model_providers.OpenAI]
# name = "OpenAI"
# base_url = ""
# wire_api = "responses"
# requires_openai_auth = true
# experimental_bearer_token = ""

[desktop]
appearanceTheme = "light"
''';

    final updated = CodexProfileConfig.toCompany(
      content,
      const CompanyProviderSettings(
        baseUrl: 'http://company.test',
        bearerToken: 'company-token',
      ),
    );

    expect(updated, contains('model_provider = "OpenAI"'));
    expect(updated, contains('model = "gpt-5.5"'));
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(updated, contains('name = "OpenAI"'));
    expect(updated, contains('base_url = "http://company.test"'));
    expect(updated, contains('wire_api = "responses"'));
    expect(updated, contains('requires_openai_auth = true'));
    expect(updated, contains('experimental_bearer_token = "company-token"'));
    expect(updated, contains('[desktop]'));
    expect(
        updated,
        isNot(
            contains('model_provider = "OpenAI"\n\n[model_providers.OpenAI]')));
    expect(updated.trim().endsWith('#'), isFalse);
  });

  test('company config updates openai table without removing other providers',
      () {
    const content = '''
model = "deepseek-v4-pro"
model_provider = "DeepSeek"

[model_providers.DeepSeek]
name = "DeepSeek"
base_url = "https://api.deepseek.com"
wire_api = "chat"
requires_openai_auth = false
experimental_bearer_token = "deep-token"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "http://old-company.test"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "old-token"

[model_providers.Qwen]
name = "Qwen"
base_url = "https://qwen.example"
''';

    final updated = CodexProfileConfig.toCompany(
      content,
      const CompanyProviderSettings(
        baseUrl: 'http://new-company.test',
        bearerToken: 'new-token',
      ),
    );

    expect(updated, contains('model = "gpt-5.5"'));
    expect(updated, contains('model_provider = "OpenAI"'));
    expect(updated, contains('[model_providers.DeepSeek]'));
    expect(updated, contains('base_url = "https://api.deepseek.com"'));
    expect(updated, contains('[model_providers.Qwen]'));
    expect(updated, contains('base_url = "https://qwen.example"'));
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(updated, contains('base_url = "http://new-company.test"'));
    expect(updated, contains('experimental_bearer_token = "new-token"'));
    expect(updated, isNot(contains('http://old-company.test')));
  });

  test('deepseek config writes model provider and provider fields', () {
    const content = '''
model = "gpt-5.5"
# model_provider = "OpenAI"

# [model_providers.OpenAI]
# name = "OpenAI"
# base_url = "http://company.test"
# wire_api = "responses"
# requires_openai_auth = true
# experimental_bearer_token = "company-token"

[desktop]
appearanceTheme = "dark"
''';

    final updated = CodexProfileConfig.toDeepSeek(
      content,
      const DeepSeekProviderSettings(
        baseUrl: 'https://api.deepseek.com',
        bearerToken: 'deep-token',
      ),
      gatewayBaseUrl: 'http://127.0.0.1:54321/v1',
    );

    expect(updated, contains('model = "deepseek-v4-pro"'));
    expect(updated, contains('model_provider = "DeepSeek"'));
    expect(updated, contains('[model_providers.DeepSeek]'));
    expect(updated, contains('name = "DeepSeek"'));
    expect(updated, contains('base_url = "http://127.0.0.1:54321/v1"'));
    expect(updated, contains('wire_api = "responses"'));
    expect(updated, contains('requires_openai_auth = true'));
    expect(updated, contains('experimental_bearer_token = "deep-token"'));
    expect(updated, contains('# [model_providers.OpenAI]'));
    expect(updated, contains('# base_url = "http://company.test"'));
  });

  test('deepseek config updates deepseek table without removing openai table',
      () {
    const content = '''
model = "gpt-5.5"
model_provider = "OpenAI"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "http://company.test"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "company-token"

[model_providers.DeepSeek]
name = "DeepSeek"
base_url = "https://old.deepseek.test"
wire_api = "chat"
requires_openai_auth = false
experimental_bearer_token = "old-token"
''';

    final updated = CodexProfileConfig.toDeepSeek(
      content,
      const DeepSeekProviderSettings(
        baseUrl: 'https://new.deepseek.test',
        bearerToken: 'new-token',
      ),
    );

    expect(updated, contains('model = "deepseek-v4-pro"'));
    expect(updated, contains('model_provider = "DeepSeek"'));
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(updated, contains('base_url = "http://company.test"'));
    expect(updated, contains('[model_providers.DeepSeek]'));
    expect(updated, contains('base_url = "https://new.deepseek.test"'));
    expect(updated, contains('experimental_bearer_token = "new-token"'));
    expect(updated, isNot(contains('https://old.deepseek.test')));
    expect(
      RegExp(r'^\[model_providers\.DeepSeek\]$', multiLine: true)
          .allMatches(updated)
          .length,
      1,
    );
  });

  test('model gateway config writes glm and qwen provider blocks', () {
    const content = '''
model = "gpt-5.5"
model_provider = "DeepSeek"

[model_providers.DeepSeek]
name = "DeepSeek"
base_url = "http://127.0.0.1:54321/v1"
wire_api = "responses"
requires_openai_auth = false
experimental_bearer_token = "deep-token"
''';

    final glm = CodexProfileConfig.toModelGateway(
      content,
      const ModelGatewaySettings(
        provider: ActiveModel.glm,
        baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
        bearerToken: 'glm-token',
        model: 'glm-5.1',
      ),
      gatewayBaseUrl: 'http://127.0.0.1:55000/v1',
    );

    expect(glm, contains('model = "glm-5.1"'));
    expect(glm, contains('model_provider = "GLM"'));
    expect(glm, contains('[model_providers.GLM]'));
    expect(glm, contains('name = "GLM"'));
    expect(glm, contains('base_url = "http://127.0.0.1:55000/v1"'));
    expect(glm, contains('wire_api = "responses"'));
    expect(glm, contains('requires_openai_auth = true'));
    expect(glm, contains('experimental_bearer_token = "glm-token"'));
    expect(glm, contains('[model_providers.DeepSeek]'));

    final qwen = CodexProfileConfig.toModelGateway(
      glm,
      const ModelGatewaySettings(
        provider: ActiveModel.qwen,
        baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
        bearerToken: 'qwen-token',
        model: 'qwen3.7-plus',
      ),
      gatewayBaseUrl: 'http://127.0.0.1:55000/v1',
    );

    expect(qwen, contains('model = "qwen3.7-plus"'));
    expect(qwen, contains('model_provider = "Qwen"'));
    expect(qwen, contains('[model_providers.Qwen]'));
    expect(qwen, contains('name = "Qwen"'));
    expect(qwen, contains('base_url = "http://127.0.0.1:55000/v1"'));
    expect(qwen, contains('experimental_bearer_token = "qwen-token"'));
    expect(qwen, contains('[model_providers.GLM]'));
    expect(qwen, contains('[model_providers.DeepSeek]'));
  });

  test('model gateway config writes model catalog pointer before tables', () {
    const content = '''
model = "gpt-5.5"

[desktop]
appearanceTheme = "dark"
''';

    final updated = CodexProfileConfig.toModelGateway(
      content,
      const ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'https://api.deepseek.com',
        bearerToken: 'deep-token',
      ),
      gatewayBaseUrl: 'http://127.0.0.1:55000/v1',
      modelCatalogPath:
          r'C:\Users\Tester\.codex\followcodex-model-catalog.json',
    );
    final lines = updated.split('\n');

    expect(
      lines.indexOf(
        r'model_catalog_json = "C:\\Users\\Tester\\.codex\\followcodex-model-catalog.json"',
      ),
      lessThan(lines.indexOf('[model_providers.DeepSeek]')),
    );
    expect(
      RegExp(r'^model_catalog_json\s*=', multiLine: true)
          .allMatches(updated)
          .length,
      1,
    );
  });

  test('model gateway config enables desktop picker auth workaround', () {
    const content = '''
model = "gpt-5.5"
''';

    final updated = CodexProfileConfig.toModelGateway(
      content,
      const ModelGatewaySettings(
        provider: ActiveModel.glm,
        baseUrl: 'https://glm.example/v4',
        bearerToken: 'glm-token',
      ),
      gatewayBaseUrl: 'http://127.0.0.1:55001/v1',
    );

    expect(updated, contains('[model_providers.GLM]'));
    expect(updated, contains('requires_openai_auth = true'));
  });

  test('personal and company configs remove custom model catalog pointer', () {
    const content = '''
model_catalog_json = "C:\\Users\\Tester\\.codex\\followcodex-model-catalog.json"
model = "deepseek-v4-pro"
model_provider = "DeepSeek"

[model_providers.DeepSeek]
name = "DeepSeek"
base_url = "http://127.0.0.1:55000/v1"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "deep-token"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "http://company.test"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "company-token"
''';

    final personal = CodexProfileConfig.toPersonal(content);
    final company = CodexProfileConfig.toCompany(
      content,
      const CompanyProviderSettings(
        baseUrl: 'http://company.test',
        bearerToken: 'company-token',
      ),
    );

    expect(personal, isNot(contains('model_catalog_json')));
    expect(personal, contains('model = "gpt-5.5"'));
    expect(company, isNot(contains('model_catalog_json')));
    expect(company, contains('model = "gpt-5.5"'));
    expect(company, contains('model_provider = "OpenAI"'));
  });

  test('model catalog writer creates codex compatible provider model entries',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('model_catalog_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final catalog = File('${tempDir.path}/followcodex-model-catalog.json');

    final writer = CodexModelCatalogWriter(
      templateLoader: () async => CodexModelCatalogWriter.fallbackTemplate,
    );
    await writer.write(
      catalog.path,
      const ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'https://api.deepseek.com',
        bearerToken: 'deep-token',
      ),
    );

    final bytes = await catalog.readAsBytes();
    final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    final models = decoded['models'] as List;

    expect(bytes.take(3), isNot([0xEF, 0xBB, 0xBF]));
    expect(models.map((model) => (model as Map)['slug']), [
      'deepseek-v4-pro',
      'deepseek-v4-flash',
    ]);
    expect(models.first, containsPair('display_name', 'DeepSeek V4 Pro'));
    expect(models.first, containsPair('model_provider', 'DeepSeek'));
    expect(models.first, containsPair('model_id', 'deepseek-v4-pro'));
    expect(models.first, containsPair('shell_type', 'shell_command'));
    expect(models.first, containsPair('visibility', 'list'));
  });

  test('model catalog writer limits desktop cache to current provider models',
      () async {
    final tempDir =
        await Directory.systemTemp.createTemp('current_model_catalog_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final catalog = File('${tempDir.path}/followcodex-model-catalog.json');
    final cache = File('${tempDir.path}/models_cache.json');

    final writer = CodexModelCatalogWriter(
      templateLoader: () async => CodexModelCatalogWriter.fallbackTemplate,
    );
    await writer.write(
      catalog.path,
      const ModelGatewaySettings(
        provider: ActiveModel.glm,
        baseUrl: 'https://glm.example/v4',
        bearerToken: 'glm-token',
        model: 'glm-5.2',
      ),
      modelsCachePath: cache.path,
    );

    final decoded =
        jsonDecode(await catalog.readAsString()) as Map<String, Object?>;
    final models = decoded['models'] as List;
    final slugs = models.map((model) => (model as Map)['slug']).toList();
    final cacheDecoded =
        jsonDecode(await cache.readAsString()) as Map<String, Object?>;
    final cacheModels = cacheDecoded['models'] as List;
    final cacheSlugs =
        cacheModels.map((model) => (model as Map)['slug']).toList();

    expect(slugs, contains('glm-5.2'));
    expect(slugs, isNot(contains('deepseek-v4-pro')));
    expect(slugs, isNot(contains('qwen3-coder-plus')));
    expect(cacheDecoded, containsPair('client_version', 'followcodex'));
    expect(cacheSlugs, slugs);
    expect(models.every((model) => (model as Map)['model_provider'] == 'GLM'),
        isTrue);
  });

  test('gateway settings store keeps settings per model provider', () async {
    final tempDir = await Directory.systemTemp.createTemp('gateway_store_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = ModelGatewaySettingsStore(
      configPath: '${tempDir.path}/model-gateway.json',
    );

    await store.write(
      const ModelGatewaySettings(
        provider: ActiveModel.glm,
        baseUrl: 'https://glm.example/v4',
        bearerToken: 'glm-token',
        model: 'glm-5',
      ),
    );
    await store.write(
      const ModelGatewaySettings(
        provider: ActiveModel.qwen,
        baseUrl: 'https://qwen.example/v1',
        bearerToken: 'qwen-token',
        model: 'qwen3.7-max',
      ),
    );

    final glm = await store.read(ActiveModel.glm);
    final qwen = await store.read(ActiveModel.qwen);
    final deepSeek = await store.read(ActiveModel.deepSeek);

    expect(glm.baseUrl, 'https://glm.example/v4');
    expect(glm.bearerToken, 'glm-token');
    expect(glm.selectedModel, 'glm-5');
    expect(qwen.baseUrl, 'https://qwen.example/v1');
    expect(qwen.bearerToken, 'qwen-token');
    expect(qwen.selectedModel, 'qwen3.7-max');
    expect(deepSeek.baseUrl, 'https://api.deepseek.com');
    expect(deepSeek.bearerToken, '');
    expect(deepSeek.selectedModel, 'deepseek-v4-pro');
  });

  test('gateway settings store reads user configured model lists', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('gateway_models_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final config = File('${tempDir.path}/model-gateway.json');
    await config.writeAsString('''
{
  "providers": {
    "GLM": {
      "base_url": "https://glm.example/v4",
      "experimental_bearer_token": "glm-token",
      "model": "glm-custom",
      "models": ["glm-custom", "glm-local"]
    }
  }
}
''');
    final store = ModelGatewaySettingsStore(configPath: config.path);

    final settings = await store.read(ActiveModel.glm);

    expect(settings.models, ['glm-custom', 'glm-local']);
    expect(settings.selectedModel, 'glm-custom');
    expect((await store.modelsFor(ActiveModel.glm)), [
      'glm-custom',
      'glm-local',
    ]);
    expect((await store.modelsFor(ActiveModel.qwen)).first, 'qwen3-coder-plus');
  });

  test('reads deepseek settings from active or commented config content', () {
    const content = '''
# [model_providers.DeepSeek]
# base_url = "https://current.deepseek.test"
# experimental_bearer_token = "deep-current"
''';

    final settings = CodexProfileConfig.readDeepSeekSettings(content);

    expect(settings.baseUrl, 'https://current.deepseek.test');
    expect(settings.bearerToken, 'deep-current');
  });

  test('reads deepseek defaults when provider is missing', () {
    final settings = CodexProfileConfig.readDeepSeekSettings(
      'model = "gpt-5.5"',
    );

    expect(settings.baseUrl, 'https://api.deepseek.com');
    expect(settings.bearerToken, '');
  });

  test('personal config does not add standalone comment markers', () {
    const content = '''
model_provider = "OpenAI"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "http://company.test"
wire_api = "responses"
requires_openai_auth = true
experimental_bearer_token = "token"
''';

    final updated = CodexProfileConfig.toPersonal(content);

    expect(updated, isNot(contains('\n#\n')));
    expect(updated.trim().endsWith('#'), isFalse);
    expect(updated, contains('# model_provider = "OpenAI"'));
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(updated, contains('base_url = "http://company.test"'));
  });

  test('reads current company settings from config content', () {
    const content = '''
# [model_providers.OpenAI]
# base_url = "http://current.test"
# experimental_bearer_token = "current-token"
''';

    final settings = CodexProfileConfig.readCompanySettings(content);

    expect(settings.baseUrl, 'http://current.test');
    expect(settings.bearerToken, 'current-token');
  });

  test('reads empty company settings when provider is missing', () {
    final settings = CodexProfileConfig.readCompanySettings(
      'model = "gpt-5.5"',
    );

    expect(settings.baseUrl, '');
    expect(settings.bearerToken, '');
  });

  test('repository clears managed model files when applying company', () async {
    final tempDir = await Directory.systemTemp.createTemp('profile_reset_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final configFile = File('${tempDir.path}/config.toml');
    await configFile.writeAsString('''
model_catalog_json = "${tempDir.path}\\followcodex-model-catalog.json"
model = "deepseek-v4-pro"
model_provider = "DeepSeek"

[model_providers.DeepSeek]
base_url = "http://127.0.0.1:55000/v1"
experimental_bearer_token = "token"
''');
    final catalog = File('${tempDir.path}/followcodex-model-catalog.json');
    await catalog.writeAsString('{"models":[]}');
    final cache = File('${tempDir.path}/models_cache.json');
    await cache.writeAsString('{"client_version":"followcodex","models":[]}');
    final repository = CodexProfileRepository(
      configPath: configFile.path,
      backupRoot: '${tempDir.path}/backups',
    );

    await repository.applyCompany(
      const CompanyProviderSettings(
        baseUrl: 'http://company.test',
        bearerToken: 'company-token',
      ),
    );

    final updated = await configFile.readAsString();
    expect(updated, isNot(contains('model_catalog_json')));
    expect(await catalog.exists(), isFalse);
    expect(await cache.exists(), isFalse);
  });

  test('repository backs up and writes personal config', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('profile_config_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final configFile = File('${tempDir.path}/config.toml');
    await configFile.writeAsString('''
model_provider = "OpenAI"

[model_providers.OpenAI]
base_url = "http://company.test"
experimental_bearer_token = "token"
''');

    final repository = CodexProfileRepository(
      configPath: configFile.path,
      backupRoot: '${tempDir.path}/backups',
    );

    await repository.applyPersonal();

    final updated = await configFile.readAsString();
    expect(updated, contains('# model_provider = "OpenAI"'));
    expect(updated, contains('[model_providers.OpenAI]'));
    expect(updated, contains('base_url = "http://company.test"'));
    expect(Directory('${tempDir.path}/backups').listSync(recursive: true),
        isNotEmpty);
  });
}
