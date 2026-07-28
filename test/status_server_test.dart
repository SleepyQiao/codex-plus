import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/codex_profile_config.dart';
import 'package:follow_codex/status_server.dart';
import 'package:follow_codex/toolbar_state.dart';

void main() {
  test('starts on a random local port and returns ok text', () async {
    final server = DeepSeekGatewayServer(
      settings: const DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:1',
        bearerToken: 'token',
      ),
    );
    addTearDown(server.stop);

    final result = await server.start();

    expect(result.running, isTrue);
    expect(result.port, greaterThan(0));

    final client = HttpClient();
    addTearDown(client.close);
    final request = await client.get('localhost', result.port!, '/');
    final response = await request.close();
    final body = await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(body, 'codex switch is ok');
  });

  test('returns configured model list for Codex gateway discovery', () async {
    final server = ModelGatewayServer(
      settings: const ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'http://127.0.0.1:1',
        bearerToken: '',
        models: [
          'deepseek-v3',
          'claude-sonnet-4',
          'gemini-2.5-pro',
        ],
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);

    Future<Map<String, Object?>> getModelList(String path) async {
      final request = await client.get('localhost', result.port!, path);
      final response = await request.close();
      final body =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

      expect(response.statusCode, HttpStatus.ok);
      return body;
    }

    final expected = {
      'data': [
        {'model': 'deepseek-v3', 'displayName': 'DeepSeek V3'},
        {'model': 'claude-sonnet-4', 'displayName': 'Claude Sonnet 4'},
        {'model': 'gemini-2.5-pro', 'displayName': 'Gemini 2.5 Pro'},
      ],
    };

    expect(await getModelList('/v1/model/list'), expected);
    expect(await getModelList('/model/list'), expected);
  });

  test('translates responses requests to DeepSeek chat completions', () async {
    late Map<String, Object?> capturedBody;
    late String? capturedAuthorization;
    late String capturedPath;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      capturedAuthorization =
          request.headers.value(HttpHeaders.authorizationHeader);
      capturedPath = request.uri.path;
      capturedBody =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-test',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': 'DeepSeek says hello'
              },
              'finish_reason': 'stop',
            },
          ],
          'usage': {
            'prompt_tokens': 3,
            'completion_tokens': 4,
            'total_tokens': 7
          },
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: 'deep-token',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-v4-pro',
      'input': [
        {
          'role': 'system',
          'content': [
            {'type': 'input_text', 'text': 'You are concise.'},
          ],
        },
        {
          'role': 'user',
          'content': 'Hello',
        },
      ],
      'temperature': 0.2,
      'max_output_tokens': 128,
    }));
    final response = await request.close();
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedPath, '/chat/completions');
    expect(capturedAuthorization, 'Bearer deep-token');
    expect(capturedBody['model'], 'deepseek-v4-pro');
    expect(capturedBody['temperature'], 0.2);
    expect(capturedBody['max_tokens'], 128);
    expect(capturedBody['stream'], isFalse);
    expect(capturedBody['messages'], [
      {'role': 'system', 'content': 'You are concise.'},
      {'role': 'user', 'content': 'Hello'},
    ]);
    expect(body['object'], 'response');
    expect(body['model'], 'deepseek-chat');
    expect(body['status'], 'completed');
    expect(body['output_text'], 'DeepSeek says hello');
    expect(body['usage'],
        {'input_tokens': 3, 'output_tokens': 4, 'total_tokens': 7});
  });

  test('maps unsupported codex model names to provider defaults', () async {
    late Map<String, Object?> capturedBody;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      capturedBody =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-model-default',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'model ok'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final logs = <String>[];
    final server = ModelGatewayServer(
      settings: ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
        model: 'deepseek-v4-flash',
      ),
      logSink: logs.add,
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'model': 'gpt-5.5', 'input': 'hello'}));
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedBody['model'], 'deepseek-v4-flash');
    expect(logs.join('\n'), contains('model=deepseek-v4-flash'));
    expect(logs.join('\n'), isNot(contains('model=gpt-5.5')));
  });

  test('writes gateway lifecycle and request metadata logs', () async {
    final logs = <String>[];
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      await utf8.decodeStream(request);
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-log',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'logged ok'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = ModelGatewayServer(
      settings: ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: 'deep-token',
      ),
      logSink: logs.add,
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'model': 'deepseek-v4-pro', 'input': 'hello'}));
    final response = await request.close();
    await utf8.decodeStream(response);
    await server.stop();

    expect(logs.any((line) => line.contains('gateway_start')), isFalse);
    expect(
      logs.any((line) =>
          line.contains('request_start') &&
          line.contains('provider=DeepSeek') &&
          line.contains('path=/v1/responses')),
      isTrue,
    );
    expect(
      logs.any((line) =>
          line.contains('upstream_response') &&
          line.contains('status=200') &&
          line.contains('provider=DeepSeek')),
      isTrue,
    );
    expect(logs.any((line) => line.contains('gateway_stop')), isFalse);
    expect(logs.join('\n'), isNot(contains('deep-token')));
    expect(logs.join('\n'), isNot(contains('hello')));
  });

  test('model probes do not write gateway call logs', () async {
    final logs = <String>[];
    final server = ModelGatewayServer(
      settings: const ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'https://api.deepseek.com',
        bearerToken: '',
      ),
      logSink: logs.add,
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request = await client.get('localhost', result.port!, '/v1/models');
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(logs, isEmpty);
  });

  test('returns gateway timeout when upstream does not answer', () async {
    final logs = <String>[];
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      await Future<void>.delayed(const Duration(seconds: 5));
    });
    addTearDown(upstreamSubscription.cancel);

    final server = ModelGatewayServer(
      settings: ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
      upstreamTimeout: const Duration(milliseconds: 50),
      logSink: logs.add,
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'model': 'deepseek-v4-pro', 'input': 'hello'}));
    final response = await request.close();
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

    expect(response.statusCode, HttpStatus.gatewayTimeout);
    expect(
      body['error'],
      containsPair('type', 'upstream_timeout'),
    );
    expect(
      logs.any((line) =>
          line.contains('upstream_error') && line.contains('TimeoutException')),
      isTrue,
    );
  });

  test('keeps the same port when switching model gateway settings', () async {
    final upstreams = <String, HttpServer>{};
    final captured = <String, Map<String, Object?>>{};
    final authorizations = <String, String?>{};
    for (final name in ['deepseek', 'glm', 'qwen']) {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      upstreams[name] = upstream;
      addTearDown(() => upstream.close(force: true));
      final subscription = upstream.listen((request) async {
        authorizations[name] =
            request.headers.value(HttpHeaders.authorizationHeader);
        captured[name] = jsonDecode(await utf8.decodeStream(request))
            as Map<String, Object?>;
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'id': 'chatcmpl-$name',
            'model': '$name-upstream',
            'choices': [
              {
                'message': {'role': 'assistant', 'content': '$name ok'},
                'finish_reason': 'stop',
              },
            ],
          }))
          ..close();
      });
      addTearDown(subscription.cancel);
    }

    final server = ModelGatewayServer(
      settings: ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'http://127.0.0.1:${upstreams['deepseek']!.port}',
        bearerToken: 'deep-token',
      ),
    );
    addTearDown(server.stop);
    final first = await server.start();
    expect(first.running, isTrue);
    final port = first.port!;

    Future<String> post(String model) async {
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.post('localhost', port, '/v1/responses');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'model': model, 'input': 'hello'}));
      final response = await request.close();
      final body =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;
      expect(response.statusCode, HttpStatus.ok);
      return body['output_text']!.toString();
    }

    expect(await post('gpt-5.4-mini'), 'deepseek ok');
    expect(authorizations['deepseek'], 'Bearer deep-token');
    expect(captured['deepseek']!['model'], 'deepseek-v4-pro');

    server.settings = ModelGatewaySettings(
      provider: ActiveModel.glm,
      baseUrl: 'http://127.0.0.1:${upstreams['glm']!.port}',
      bearerToken: 'glm-token',
    );
    final second = await server.start();
    expect(second.port, port);
    expect(await post('gpt-5.4-mini'), 'glm ok');
    expect(authorizations['glm'], 'Bearer glm-token');
    expect(captured['glm']!['model'], 'glm-4.5');

    server.settings = ModelGatewaySettings(
      provider: ActiveModel.qwen,
      baseUrl: 'http://127.0.0.1:${upstreams['qwen']!.port}',
      bearerToken: 'qwen-token',
    );
    final third = await server.start();
    expect(third.port, port);
    expect(await post('gpt-5.4-mini'), 'qwen ok');
    expect(authorizations['qwen'], 'Bearer qwen-token');
    expect(captured['qwen']!['model'], 'qwen3-coder-plus');
  });

  test('accepts responses path without v1 for Codex base url behavior',
      () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-short-path',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'short path ok'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request = await client.post('localhost', result.port!, '/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'model': 'deepseek-chat', 'input': 'hello'}));
    final response = await request.close();
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

    expect(response.statusCode, HttpStatus.ok);
    expect(body['output_text'], 'short path ok');
  });

  test('does not duplicate chat completions path in provider base url',
      () async {
    final capturedPaths = <String, String>{};
    final upstreams = <String, HttpServer>{};
    for (final name in ['glm', 'qwen']) {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      upstreams[name] = upstream;
      addTearDown(() => upstream.close(force: true));
      final subscription = upstream.listen((request) async {
        capturedPaths[name] = request.uri.path;
        await utf8.decodeStream(request);
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'id': 'chatcmpl-$name',
            'model': name,
            'choices': [
              {
                'message': {'role': 'assistant', 'content': '$name ok'},
                'finish_reason': 'stop',
              },
            ],
          }))
          ..close();
      });
      addTearDown(subscription.cancel);
    }

    final server = ModelGatewayServer(
      settings: ModelGatewaySettings(
        provider: ActiveModel.glm,
        baseUrl:
            'http://127.0.0.1:${upstreams['glm']!.port}/api/paas/v4/chat/completions',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    Future<void> post() async {
      final client = HttpClient();
      addTearDown(client.close);
      final request =
          await client.post('localhost', result.port!, '/v1/responses');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'model': 'gpt-5.4-mini', 'input': 'hello'}));
      final response = await request.close();
      await utf8.decodeStream(response);
      expect(response.statusCode, HttpStatus.ok);
    }

    await post();
    server.settings = ModelGatewaySettings(
      provider: ActiveModel.qwen,
      baseUrl:
          'http://127.0.0.1:${upstreams['qwen']!.port}/compatible-mode/v1/chat/completions',
      bearerToken: '',
    );
    await post();

    expect(capturedPaths['glm'], '/api/paas/v4/chat/completions');
    expect(capturedPaths['qwen'], '/compatible-mode/v1/chat/completions');
  });

  test('normalizes codex-only roles before forwarding to DeepSeek', () async {
    late List<Object?> capturedMessages;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      final body =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      capturedMessages = body['messages'] as List<Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-roles',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'roles ok'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'instructions': 'You are Codex.',
      'input': [
        {
          'type': 'message',
          'role': 'developer',
          'content': [
            {'type': 'input_text', 'text': 'Follow project instructions.'},
          ],
        },
        {
          'type': 'message',
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': 'Hello'},
          ],
        },
        {
          'type': 'message',
          'role': 'developer',
          'content': 'Collaboration Mode: Default',
        },
        {
          'type': 'message',
          'role': 'latest_reminder',
          'content': 'Keep the reply brief.',
        },
        {
          'type': 'message',
          'role': 'unknown_codex_role',
          'content': 'Fallback content.',
        },
      ],
    }));
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedMessages, [
      {
        'role': 'system',
        'content':
            'You are Codex.\n\nFollow project instructions.\n\nCollaboration Mode: Default',
      },
      {'role': 'user', 'content': 'Hello'},
      {'role': 'user', 'content': 'Keep the reply brief.'},
      {'role': 'user', 'content': 'Fallback content.'},
    ]);
  });

  test('forwards responses function tools to chat completions', () async {
    late Map<String, Object?> capturedBody;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      capturedBody =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-tools',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'tools ok'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'input': 'archive this thread',
      'tools': [
        {
          'type': 'function',
          'name': 'set_thread_archived',
          'description': 'Archive a Codex thread.',
          'parameters': {
            'type': 'object',
            'properties': {
              'thread_id': {'type': 'string'},
            },
            'required': ['thread_id'],
          },
        },
      ],
      'tool_choice': 'auto',
    }));
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedBody['tool_choice'], 'auto');
    expect(capturedBody['thinking'], {
      'type': 'disabled',
    });
    expect(capturedBody['tools'], [
      {
        'type': 'function',
        'function': {
          'name': 'set_thread_archived',
          'description': 'Archive a Codex thread.',
          'parameters': {
            'type': 'object',
            'properties': {
              'thread_id': {'type': 'string'},
            },
            'required': ['thread_id'],
          },
        },
      },
    ]);
  });

  test('keeps thinking payload provider specific for tool requests', () async {
    final providers = <ActiveModel, String>{
      ActiveModel.deepSeek: 'deepseek',
      ActiveModel.glm: 'glm',
      ActiveModel.qwen: 'qwen',
    };
    final captured = <ActiveModel, Map<String, Object?>>{};

    for (final entry in providers.entries) {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => upstream.close(force: true));
      final subscription = upstream.listen((request) async {
        captured[entry.key] = jsonDecode(await utf8.decodeStream(request))
            as Map<String, Object?>;
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'id': 'chatcmpl-${entry.value}',
            'model': entry.value,
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'tools ok'},
                'finish_reason': 'stop',
              },
            ],
          }))
          ..close();
      });
      addTearDown(subscription.cancel);

      final server = ModelGatewayServer(
        settings: ModelGatewaySettings(
          provider: entry.key,
          baseUrl: 'http://127.0.0.1:${upstream.port}',
          bearerToken: '',
        ),
      );
      addTearDown(server.stop);
      final result = await server.start();

      final client = HttpClient();
      addTearDown(client.close);
      final request =
          await client.post('localhost', result.port!, '/v1/responses');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({
        'model': 'gpt-5.4-mini',
        'input': 'archive this thread',
        'tools': [
          {
            'type': 'function',
            'name': 'set_thread_archived',
            'parameters': {'type': 'object'},
          },
        ],
      }));
      final response = await request.close();
      await utf8.decodeStream(response);

      expect(response.statusCode, HttpStatus.ok);
    }

    expect(captured[ActiveModel.deepSeek]!['thinking'], {'type': 'disabled'});
    expect(captured[ActiveModel.glm]!.containsKey('thinking'), isFalse);
    expect(captured[ActiveModel.qwen]!.containsKey('thinking'), isFalse);
    expect(captured[ActiveModel.glm]!['tools'], isA<List>());
    expect(captured[ActiveModel.qwen]!['tools'], isA<List>());
  });

  test('translates upstream tool calls into responses function_call output',
      () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      await utf8.decodeStream(request);
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-tool-call',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': null,
                'tool_calls': [
                  {
                    'id': 'call_archive',
                    'type': 'function',
                    'function': {
                      'name': 'set_thread_archived',
                      'arguments': '{"thread_id":"abc"}',
                    },
                  },
                ],
              },
              'finish_reason': 'tool_calls',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'model': 'deepseek-chat', 'input': 'archive'}));
    final response = await request.close();
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

    expect(response.statusCode, HttpStatus.ok);
    expect(body['status'], 'requires_action');
    expect(body['output_text'], '');
    expect(body['output'], [
      {
        'id': 'call_archive',
        'type': 'function_call',
        'status': 'completed',
        'call_id': 'call_archive',
        'name': 'set_thread_archived',
        'arguments': '{"thread_id":"abc"}',
      },
    ]);
  });

  test('streams upstream tool calls as function_call response items', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      await utf8.decodeStream(request);
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-tool-call-stream',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': null,
                'tool_calls': [
                  {
                    'id': 'call_search',
                    'type': 'function',
                    'function': {
                      'name': 'skill_openai_docs',
                      'arguments': '{"query":"archive thread"}',
                    },
                  },
                ],
              },
              'finish_reason': 'tool_calls',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'stream': true,
      'input': 'look it up',
    }));
    final response = await request.close();
    final body = await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(body, contains('event: response.output_item.added'));
    expect(body, contains('"type":"function_call"'));
    expect(body, contains('"name":"skill_openai_docs"'));
    expect(body, contains('"arguments":"{\\"query\\":\\"archive thread\\"}"'));
    expect(body, contains('event: response.output_item.done'));
    expect(body, contains('event: response.completed'));
  });

  test('converts responses function call history back to chat messages',
      () async {
    late List<Object?> capturedMessages;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      final body =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      capturedMessages = body['messages'] as List<Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-tool-result',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'done'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'input': [
        {
          'type': 'function_call',
          'call_id': 'call_archive',
          'name': 'set_thread_archived',
          'arguments': '{"thread_id":"abc"}',
        },
        {
          'type': 'function_call_output',
          'call_id': 'call_archive',
          'output': 'archived',
        },
      ],
    }));
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedMessages, [
      {
        'role': 'assistant',
        'content': '',
        'tool_calls': [
          {
            'id': 'call_archive',
            'type': 'function',
            'function': {
              'name': 'set_thread_archived',
              'arguments': '{"thread_id":"abc"}',
            },
          },
        ],
      },
      {
        'role': 'tool',
        'tool_call_id': 'call_archive',
        'content': 'archived',
      },
    ]);
  });

  test('drops responses function calls that do not have tool outputs',
      () async {
    late List<Object?> capturedMessages;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      final body =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      capturedMessages = body['messages'] as List<Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-unpaired-tool',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'safe history'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'input': [
        {
          'role': 'user',
          'content': 'Use a tool, then continue.',
        },
        {
          'type': 'function_call',
          'call_id': 'call_missing_output',
          'name': 'set_thread_archived',
          'arguments': '{"thread_id":"abc"}',
        },
        {
          'role': 'user',
          'content': 'Continue without the tool result.',
        },
      ],
    }));
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedMessages, [
      {'role': 'user', 'content': 'Use a tool, then continue.'},
      {'role': 'user', 'content': 'Continue without the tool result.'},
    ]);
  });

  test('groups consecutive responses function calls with their tool outputs',
      () async {
    late List<Object?> capturedMessages;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      final body =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      capturedMessages = body['messages'] as List<Object?>;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-grouped-tools',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'grouped history'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'input': [
        {
          'type': 'function_call',
          'call_id': 'call_query',
          'name': 'query',
          'arguments': '{"q":"codex"}',
        },
        {
          'type': 'function_call',
          'call_id': 'call_count',
          'name': 'count',
          'arguments': '{"kind":"threads"}',
        },
        {
          'type': 'function_call_output',
          'call_id': 'call_query',
          'output': 'query result',
        },
        {
          'type': 'function_call_output',
          'call_id': 'call_count',
          'output': '2',
        },
      ],
    }));
    final response = await request.close();
    await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(capturedMessages, [
      {
        'role': 'assistant',
        'content': '',
        'tool_calls': [
          {
            'id': 'call_query',
            'type': 'function',
            'function': {'name': 'query', 'arguments': '{"q":"codex"}'},
          },
          {
            'id': 'call_count',
            'type': 'function',
            'function': {'name': 'count', 'arguments': '{"kind":"threads"}'},
          },
        ],
      },
      {
        'role': 'tool',
        'tool_call_id': 'call_query',
        'content': 'query result',
      },
      {
        'role': 'tool',
        'tool_call_id': 'call_count',
        'content': '2',
      },
    ]);
  });

  test('streams responses events through response completed', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-stream',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'stream ok'},
              'finish_reason': 'stop',
            },
          ],
          'usage': {
            'prompt_tokens': 5,
            'completion_tokens': 6,
            'total_tokens': 11,
          },
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'stream': true,
      'input': 'Hello',
    }));
    final response = await request.close();
    final body = await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(response.headers.contentType?.mimeType, 'text/event-stream');
    expect(body, contains('event: response.output_text.delta'));
    expect(body, contains('"delta":"stream ok"'));
    expect(body, contains('event: response.completed'));
    expect(body, contains('"input_tokens":5'));
    expect(body, contains('"output_tokens":6'));
    expect(body, isNot(contains('"prompt_tokens"')));
    expect(body, contains('[DONE]'));
  });

  test('streams non-ascii response text as utf8 bytes', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamSubscription = upstream.listen((request) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'id': 'chatcmpl-nonascii',
          'model': 'deepseek-chat',
          'choices': [
            {
              'message': {'role': 'assistant', 'content': '我是 Claude，已连接。'},
              'finish_reason': 'stop',
            },
          ],
        }))
        ..close();
    });
    addTearDown(upstreamSubscription.cancel);

    final server = DeepSeekGatewayServer(
      settings: DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:${upstream.port}',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'model': 'deepseek-chat',
      'stream': true,
      'input': 'Hello',
    }));
    final response = await request.close();
    final body = await utf8.decodeStream(response);

    expect(response.statusCode, HttpStatus.ok);
    expect(body, contains('我是 Claude，已连接。'));
    expect(body, contains('event: response.completed'));
    expect(body, contains('[DONE]'));
  });

  test('returns full OpenAI-compatible model list for Codex model probes',
      () async {
    final server = ModelGatewayServer(
      settings: const ModelGatewaySettings(
        provider: ActiveModel.deepSeek,
        baseUrl: 'http://127.0.0.1:1',
        bearerToken: '',
        models: [
          'deepseek-v4-pro',
          'deepseek-v4-flash',
        ],
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request = await client.get('localhost', result.port!, '/v1/models');
    final response = await request.close();
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

    expect(response.statusCode, HttpStatus.ok);
    expect(body['object'], 'list');
    expect(body['data'], [
      {
        'id': 'deepseek-v4-pro',
        'object': 'model',
        'created': 0,
        'owned_by': 'DeepSeek',
      },
      {
        'id': 'deepseek-v4-flash',
        'object': 'model',
        'created': 0,
        'owned_by': 'DeepSeek',
      },
    ]);
  });

  test('returns bad request for non-json responses payload', () async {
    final server = DeepSeekGatewayServer(
      settings: const DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:1',
        bearerToken: '',
      ),
    );
    addTearDown(server.stop);
    final result = await server.start();

    final client = HttpClient();
    addTearDown(client.close);
    final request =
        await client.post('localhost', result.port!, '/v1/responses');
    request.write('not json');
    final response = await request.close();
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;

    expect(response.statusCode, HttpStatus.badRequest);
    expect(body['error'], isA<Map<String, Object?>>());
  });

  test('stop closes the local gateway server port', () async {
    final server = DeepSeekGatewayServer(
      settings: const DeepSeekProviderSettings(
        baseUrl: 'http://127.0.0.1:1',
        bearerToken: 'token',
      ),
    );
    addTearDown(server.stop);

    final result = await server.start();
    expect(result.running, isTrue);
    final port = result.port!;

    await server.stop();

    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 250);
    addTearDown(client.close);

    expect(
      () async => client.get('localhost', port, '/'),
      throwsA(isA<SocketException>()),
    );
  });
}
