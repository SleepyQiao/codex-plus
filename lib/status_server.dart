import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'codex_profile_config.dart';

class ToolbarStatusServerResult {
  const ToolbarStatusServerResult({
    required this.running,
    this.port,
    this.error,
  });

  final bool running;
  final int? port;
  final Object? error;
}

class ModelGatewayServer {
  static String get defaultLogPath =>
      '${Directory.systemTemp.path}\\follow_codex_gateway.log';

  ModelGatewayServer({
    required ModelGatewaySettings settings,
    void Function(String line)? logSink,
    Duration upstreamTimeout = const Duration(seconds: 60),
  })  : _settings = settings,
        _logSink = logSink ?? _defaultLogSink,
        _upstreamTimeout = upstreamTimeout;

  ModelGatewaySettings _settings;
  final void Function(String line) _logSink;
  final Duration _upstreamTimeout;
  HttpClient? _client = HttpClient();
  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;

  int? get port => _server?.port;

  set settings(ModelGatewaySettings value) {
    _settings = value;
  }

  Future<ToolbarStatusServerResult> start() async {
    final runningPort = _server?.port;
    if (runningPort != null) {
      return ToolbarStatusServerResult(running: true, port: runningPort);
    }

    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _client ??= HttpClient();
      _server = server;
      _subscription = server.listen(_handleRequest);
      return ToolbarStatusServerResult(running: true, port: server.port);
    } catch (error) {
      return ToolbarStatusServerResult(running: false, error: error);
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    await _server?.close(force: true);
    _server = null;
    _client?.close(force: true);
    _client = null;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final stopwatch = Stopwatch()..start();
    try {
      if (request.method == 'GET' && request.uri.path == '/') {
        _writeText(request, HttpStatus.ok, 'codex switch is ok');
        return;
      }

      if (request.method == 'GET' && _isModelListPath(request.uri.path)) {
        _writeJson(request, HttpStatus.ok, _modelListBody());
        return;
      }

      if (request.method == 'GET' && _isModelsPath(request.uri.path)) {
        _writeJson(request, HttpStatus.ok, _modelsBody());
        return;
      }

      if (request.method == 'POST' && _isResponsesPath(request.uri.path)) {
        _logCall(
          'request_start provider=${_settings.providerName} '
          'method=${request.method} path=${request.uri.path}',
        );
        await _handleResponsesRequest(request, stopwatch);
        return;
      }

      _writeJson(
        request,
        HttpStatus.notFound,
        _errorBody('not_found', 'Route not found.'),
      );
    } catch (error) {
      _log(
        'request_error provider=${_settings.providerName} '
        'path=${request.uri.path} error=$error '
        'elapsed_ms=${stopwatch.elapsedMilliseconds}',
      );
      try {
        _writeJson(
          request,
          HttpStatus.internalServerError,
          _errorBody('gateway_error', error.toString()),
        );
      } catch (_) {
        try {
          await request.response.close();
        } catch (_) {}
      }
    }
  }

  Future<void> _handleResponsesRequest(
    HttpRequest request,
    Stopwatch stopwatch,
  ) async {
    final payload = await _readJsonObject(request);
    if (payload == null) {
      _log(
        'request_bad_json provider=${_settings.providerName} '
        'path=${request.uri.path}',
      );
      _writeJson(
        request,
        HttpStatus.badRequest,
        _errorBody('bad_request', 'Expected a JSON object request body.'),
      );
      return;
    }

    final client = _client ??= HttpClient();
    final upstreamUri = _chatCompletionsUri(_settings.baseUrl);
    final chatCompletionsPayload = _toChatCompletionsPayload(payload);
    _log(
      'upstream_request provider=${_settings.providerName} '
      'uri=${_redactUri(upstreamUri)} '
      'model=${chatCompletionsPayload['model']}',
    );
    final upstream = await client.postUrl(upstreamUri);
    upstream.headers.contentType = ContentType.json;
    if (_settings.bearerToken.trim().isNotEmpty) {
      upstream.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${_settings.bearerToken.trim()}',
      );
    }
    upstream.write(jsonEncode(chatCompletionsPayload));

    HttpClientResponse upstreamResponse;
    String upstreamBodyText;
    try {
      upstreamResponse = await upstream.close().timeout(_upstreamTimeout);
      upstreamBodyText =
          await utf8.decodeStream(upstreamResponse).timeout(_upstreamTimeout);
    } on TimeoutException catch (error) {
      _log(
        'upstream_error provider=${_settings.providerName} '
        'error=${error.runtimeType} timeout_ms=${_upstreamTimeout.inMilliseconds}',
      );
      _writeJson(
        request,
        HttpStatus.gatewayTimeout,
        _errorBody(
          'upstream_timeout',
          '${_settings.providerName} did not answer within '
              '${_upstreamTimeout.inSeconds} seconds.',
        ),
      );
      return;
    } catch (error) {
      _log(
        'upstream_error provider=${_settings.providerName} error=$error',
      );
      _writeJson(
        request,
        HttpStatus.badGateway,
        _errorBody('upstream_error', error.toString()),
      );
      return;
    }
    _log(
      'upstream_response provider=${_settings.providerName} '
      'status=${upstreamResponse.statusCode} bytes=${upstreamBodyText.length}',
    );
    final upstreamBody = _decodeJsonObject(upstreamBodyText);
    if (upstreamResponse.statusCode < 200 ||
        upstreamResponse.statusCode >= 300) {
      _writeJson(
        request,
        upstreamResponse.statusCode,
        upstreamBody ?? _errorBody('upstream_error', upstreamBodyText),
      );
      return;
    }

    if (upstreamBody == null) {
      _writeJson(
        request,
        HttpStatus.badGateway,
        _errorBody(
          'bad_gateway',
          '${_settings.providerName} returned a non-object response.',
        ),
      );
      return;
    }

    final responsePayload = _toResponsesPayload(upstreamBody, payload);
    if (payload['stream'] == true) {
      _writeResponsesSse(request, responsePayload);
      _log(
        'request_done provider=${_settings.providerName} '
        'status=${HttpStatus.ok} stream=true '
        'elapsed_ms=${stopwatch.elapsedMilliseconds}',
      );
      return;
    }

    _writeJson(request, HttpStatus.ok, responsePayload);
    _log(
      'request_done provider=${_settings.providerName} '
      'status=${HttpStatus.ok} stream=false '
      'elapsed_ms=${stopwatch.elapsedMilliseconds}',
    );
  }

  bool _isResponsesPath(String path) {
    return path == '/v1/responses' || path == '/responses';
  }

  bool _isModelListPath(String path) {
    return path == '/v1/model/list' || path == '/model/list';
  }

  bool _isModelsPath(String path) {
    return path == '/v1/models' || path == '/models';
  }

  Future<Map<String, Object?>?> _readJsonObject(HttpRequest request) async {
    try {
      return _decodeJsonObject(await utf8.decodeStream(request));
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?>? _decodeJsonObject(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.cast<String, Object?>();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Map<String, Object?> _toChatCompletionsPayload(Map<String, Object?> payload) {
    final messages = <Map<String, Object?>>[];
    final instructions = _contentToText(payload['instructions']);
    if (instructions.trim().isNotEmpty) {
      messages.add({'role': 'system', 'content': instructions});
    }
    messages.addAll(_toMessages(payload['input']));

    final chatPayload = <String, Object?>{
      'model': _toProviderModel(payload['model']),
      'messages': _collapseSystemMessagesToHead(messages),
      'stream': false,
    };

    void copy(String from, String to) {
      if (payload.containsKey(from) && payload[from] != null) {
        chatPayload[to] = payload[from];
      }
    }

    copy('temperature', 'temperature');
    copy('top_p', 'top_p');
    copy('presence_penalty', 'presence_penalty');
    copy('frequency_penalty', 'frequency_penalty');
    copy('max_output_tokens', 'max_tokens');
    final tools = _toChatTools(payload['tools']);
    if (tools.isNotEmpty) {
      chatPayload['tools'] = tools;
      if (_settings.providerName == 'DeepSeek') {
        chatPayload['thinking'] = {'type': 'disabled'};
      }
      if (payload['tool_choice'] != null) {
        chatPayload['tool_choice'] = payload['tool_choice'];
      }
    }
    return chatPayload;
  }

  List<Map<String, Object?>> _toChatTools(Object? tools) {
    if (tools is! List) {
      return const [];
    }
    return tools.map(_toChatTool).whereType<Map<String, Object?>>().toList();
  }

  Map<String, Object?>? _toChatTool(Object? tool) {
    if (tool is! Map) {
      return null;
    }
    final type = tool['type']?.toString();
    if (type != 'function') {
      return null;
    }
    final name = tool['name']?.toString();
    if (name == null || name.trim().isEmpty) {
      return null;
    }
    return {
      'type': 'function',
      'function': {
        'name': name,
        if (tool['description'] != null)
          'description': tool['description'].toString(),
        'parameters': tool['parameters'] ?? <String, Object?>{'type': 'object'},
      },
    };
  }

  String _toProviderModel(Object? model) {
    final value = model?.toString().trim();
    if (value == null || value.isEmpty || value.startsWith('gpt-')) {
      return _settings.selectedModel;
    }
    return value;
  }

  List<Map<String, Object?>> _toMessages(Object? input) {
    if (input is String) {
      return [
        {'role': 'user', 'content': input},
      ];
    }
    if (input is! List) {
      return [
        {'role': 'user', 'content': input?.toString() ?? ''},
      ];
    }

    final functionOutputs = <String, Map>{};
    for (final entry in input) {
      if (entry is Map) {
        final type = entry['type']?.toString();
        if (type == 'function_call_output') {
          final callId = _functionCallId(entry);
          if (callId != null) {
            functionOutputs[callId] = entry;
          }
        }
      }
    }

    final messages = <Map<String, Object?>>[];
    var index = 0;
    while (index < input.length) {
      final entry = input[index];
      if (entry is Map) {
        final type = entry['type']?.toString();
        if (type == 'function_call') {
          final toolCalls = <Map<String, Object?>>[];
          final toolMessages = <Map<String, Object?>>[];
          final seenCallIds = <String>{};
          while (index < input.length) {
            final callEntry = input[index];
            if (callEntry is! Map ||
                callEntry['type']?.toString() != 'function_call') {
              break;
            }
            final callId = _functionCallId(callEntry);
            final output = callId == null ? null : functionOutputs[callId];
            if (callId != null &&
                output != null &&
                seenCallIds.add(callId)) {
              toolCalls.add(_toChatToolCall(callEntry, callId));
              toolMessages.add(_toChatToolMessage(output, callId));
            }
            index += 1;
          }
          if (toolCalls.isNotEmpty) {
            messages.add({
              'role': 'assistant',
              'content': '',
              'tool_calls': toolCalls,
            });
            messages.addAll(toolMessages);
          }
          continue;
        }
        if (type == 'function_call_output') {
          index += 1;
          continue;
        }
        messages.add({
          'role': _toChatRole(entry['role']),
          'content': _contentToText(entry['content']),
        });
        index += 1;
        continue;
      }
      messages.add({
        'role': 'user',
        'content': entry.toString(),
      });
      index += 1;
    }
    return messages;
  }

  String? _functionCallId(Map entry) {
    final callId = entry['call_id']?.toString().trim();
    if (callId != null && callId.isNotEmpty) {
      return callId;
    }
    final id = entry['id']?.toString().trim();
    if (id != null && id.isNotEmpty) {
      return id;
    }
    return null;
  }

  Map<String, Object?> _toChatToolCall(Map entry, String callId) {
    return {
      'id': callId,
      'type': 'function',
      'function': {
        'name': entry['name']?.toString() ?? '',
        'arguments': entry['arguments']?.toString() ?? '{}',
      },
    };
  }

  Map<String, Object?> _toChatToolMessage(Map entry, String callId) {
    return {
      'role': 'tool',
      'tool_call_id': callId,
      'content': _contentToText(entry['output']),
    };
  }

  String _toChatRole(Object? role) {
    switch (role?.toString()) {
      case 'system':
      case 'developer':
        return 'system';
      case 'assistant':
        return 'assistant';
      case 'tool':
        return 'tool';
      case 'user':
      case 'latest_reminder':
      default:
        return 'user';
    }
  }

  List<Map<String, Object?>> _collapseSystemMessagesToHead(
    List<Map<String, Object?>> messages,
  ) {
    final systemChunks = <String>[];
    final rest = <Map<String, Object?>>[];

    for (final message in messages) {
      if (message['role'] == 'system') {
        final content = message['content']?.toString().trim();
        if (content != null && content.isNotEmpty) {
          systemChunks.add(content);
        }
        continue;
      }
      rest.add(message);
    }

    if (systemChunks.isEmpty) {
      return rest;
    }
    return [
      {'role': 'system', 'content': systemChunks.join('\n\n')},
      ...rest,
    ];
  }

  String _contentToText(Object? content) {
    if (content == null) {
      return '';
    }
    if (content is String) {
      return content;
    }
    if (content is List) {
      return content
          .map((part) {
            if (part is Map) {
              final text = part['text'];
              if (text != null) {
                return text.toString();
              }
              final value = part['content'];
              if (value != null) {
                return value.toString();
              }
            }
            return part.toString();
          })
          .where((part) => part.isNotEmpty)
          .join('\n');
    }
    if (content is Map && content['text'] != null) {
      return content['text'].toString();
    }
    return content.toString();
  }

  Map<String, Object?> _toResponsesPayload(
    Map<String, Object?> chatPayload,
    Map<String, Object?> originalPayload,
  ) {
    final upstreamId = chatPayload['id']?.toString() ??
        '${DateTime.now().microsecondsSinceEpoch}';
    final responseId =
        upstreamId.startsWith('resp_') ? upstreamId : 'resp_$upstreamId';
    final choices = chatPayload['choices'];
    final firstChoice =
        choices is List && choices.isNotEmpty ? choices.first : null;
    final message = firstChoice is Map ? firstChoice['message'] : null;
    final role = message is Map
        ? message['role']?.toString() ?? 'assistant'
        : 'assistant';
    final text = message is Map ? _contentToText(message['content']) : '';
    final toolCalls = message is Map ? _toResponsesToolCalls(message) : null;
    final finishReason =
        firstChoice is Map ? firstChoice['finish_reason']?.toString() : null;
    final status = toolCalls != null && toolCalls.isNotEmpty
        ? 'requires_action'
        : finishReason == null || finishReason == 'stop'
            ? 'completed'
            : 'incomplete';
    final output = toolCalls != null && toolCalls.isNotEmpty
        ? toolCalls
        : [
            {
              'id': 'msg_$upstreamId',
              'type': 'message',
              'status': status,
              'role': role,
              'content': [
                {
                  'type': 'output_text',
                  'text': text,
                  'annotations': <Object>[],
                },
              ],
            },
          ];

    return {
      'id': responseId,
      'object': 'response',
      'created_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'model': chatPayload['model'] ?? originalPayload['model'],
      'status': status,
      'output': output,
      'output_text': toolCalls != null && toolCalls.isNotEmpty ? '' : text,
      'usage': _toResponsesUsage(chatPayload['usage']),
    };
  }

  List<Map<String, Object?>>? _toResponsesToolCalls(Map message) {
    final toolCalls = message['tool_calls'];
    if (toolCalls is! List || toolCalls.isEmpty) {
      return null;
    }
    return toolCalls
        .map((toolCall) {
          if (toolCall is! Map) {
            return null;
          }
          final function = toolCall['function'];
          if (function is! Map) {
            return null;
          }
          final callId = toolCall['id']?.toString() ??
              'call_${DateTime.now().microsecondsSinceEpoch}';
          return {
            'id': callId,
            'type': 'function_call',
            'status': 'completed',
            'call_id': callId,
            'name': function['name']?.toString() ?? '',
            'arguments': function['arguments']?.toString() ?? '{}',
          };
        })
        .whereType<Map<String, Object?>>()
        .toList();
  }

  Map<String, Object?> _toResponsesUsage(Object? usage) {
    if (usage is! Map) {
      return {
        'input_tokens': 0,
        'output_tokens': 0,
        'total_tokens': 0,
      };
    }
    final inputTokens = _toInt(usage['input_tokens'] ?? usage['prompt_tokens']);
    final outputTokens =
        _toInt(usage['output_tokens'] ?? usage['completion_tokens']);
    final totalTokens = _toInt(usage['total_tokens']) ??
        ((inputTokens ?? 0) + (outputTokens ?? 0));
    return {
      'input_tokens': inputTokens ?? 0,
      'output_tokens': outputTokens ?? 0,
      'total_tokens': totalTokens,
    };
  }

  int? _toInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.round();
    }
    return int.tryParse(value?.toString() ?? '');
  }

  void _writeResponsesSse(
    HttpRequest request,
    Map<String, Object?> response,
  ) {
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType('text', 'event-stream')
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-cache')
      ..headers.set(HttpHeaders.connectionHeader, 'keep-alive');

    final responseId = response['id']?.toString() ?? 'resp_gateway';
    final model = response['model'];
    final createdAt = response['created_at'];
    final outputText = response['output_text']?.toString() ?? '';
    final itemId = _firstOutputMessageId(response) ?? 'msg_$responseId';
    final completed = Map<String, Object?>.from(response);

    _writeSseEvent(request, 'response.created', {
      'type': 'response.created',
      'response': {
        'id': responseId,
        'object': 'response',
        'created_at': createdAt,
        'model': model,
        'status': 'in_progress',
        'output': <Object>[],
      },
    });
    _writeSseEvent(request, 'response.output_item.added', {
      'type': 'response.output_item.added',
      'output_index': 0,
      'item': {
        'id': itemId,
        'type': 'message',
        'status': 'in_progress',
        'role': 'assistant',
        'content': <Object>[],
      },
    });
    _writeSseEvent(request, 'response.content_part.added', {
      'type': 'response.content_part.added',
      'item_id': itemId,
      'output_index': 0,
      'content_index': 0,
      'part': {
        'type': 'output_text',
        'text': '',
        'annotations': <Object>[],
      },
    });
    if (outputText.isNotEmpty) {
      _writeSseEvent(request, 'response.output_text.delta', {
        'type': 'response.output_text.delta',
        'item_id': itemId,
        'output_index': 0,
        'content_index': 0,
        'delta': outputText,
      });
    }
    _writeSseEvent(request, 'response.output_text.done', {
      'type': 'response.output_text.done',
      'item_id': itemId,
      'output_index': 0,
      'content_index': 0,
      'text': outputText,
    });
    _writeSseEvent(request, 'response.content_part.done', {
      'type': 'response.content_part.done',
      'item_id': itemId,
      'output_index': 0,
      'content_index': 0,
      'part': {
        'type': 'output_text',
        'text': outputText,
        'annotations': <Object>[],
      },
    });
    _writeSseEvent(request, 'response.output_item.done', {
      'type': 'response.output_item.done',
      'output_index': 0,
      'item': _firstOutputMessage(response) ??
          {
            'id': itemId,
            'type': 'message',
            'status': response['status'] ?? 'completed',
            'role': 'assistant',
            'content': [
              {
                'type': 'output_text',
                'text': outputText,
                'annotations': <Object>[],
              },
            ],
          },
    });
    completed['status'] = completed['status'] ?? 'completed';
    _writeSseEvent(request, 'response.completed', {
      'type': 'response.completed',
      'response': completed,
    });
    request.response
      ..add(utf8.encode('data: [DONE]\n\n'))
      ..close();
  }

  Map<String, Object?>? _firstOutputMessage(Map<String, Object?> response) {
    final output = response['output'];
    if (output is List && output.isNotEmpty && output.first is Map) {
      return (output.first as Map).cast<String, Object?>();
    }
    return null;
  }

  String? _firstOutputMessageId(Map<String, Object?> response) {
    return _firstOutputMessage(response)?['id']?.toString();
  }

  void _writeSseEvent(
    HttpRequest request,
    String event,
    Map<String, Object?> payload,
  ) {
    request.response.add(
      utf8.encode('event: $event\n' 'data: ${jsonEncode(payload)}\n\n'),
    );
  }

  Uri _chatCompletionsUri(String baseUrl) {
    final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final normalized = trimmed.endsWith('/chat/completions')
        ? trimmed
        : '$trimmed/chat/completions';
    return Uri.parse(normalized);
  }

  void _writeText(HttpRequest request, int statusCode, String body) {
    request.response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.text
      ..add(utf8.encode(body))
      ..close();
  }

  void _writeJson(
    HttpRequest request,
    int statusCode,
    Map<String, Object?> body,
  ) {
    request.response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.json
      ..add(utf8.encode(jsonEncode(body)))
      ..close();
  }

  Map<String, Object?> _modelsBody() {
    return {
      'object': 'list',
      'data': _settings.availableModels
          .map((model) => {
                'id': model,
                'object': 'model',
                'created': 0,
                'owned_by': _settings.providerName,
              })
          .toList(),
    };
  }

  Map<String, Object?> _modelListBody() {
    return {
      'data': _settings.availableModels
          .map((model) => {
                'model': model,
                'displayName': _modelDisplayName(model),
              })
          .toList(),
    };
  }

  String _modelDisplayName(String model) {
    return model
        .split(RegExp(r'[-_\s]+'))
        .where((part) => part.isNotEmpty)
        .map(_modelDisplayNamePart)
        .join(' ');
  }

  String _modelDisplayNamePart(String part) {
    final lower = part.toLowerCase();
    return switch (lower) {
      'deepseek' => 'DeepSeek',
      'glm' => 'GLM',
      'qwen' => 'Qwen',
      _ when lower.startsWith('v') && lower.length > 1 =>
        'V${lower.substring(1)}',
      _ => '${lower.substring(0, 1).toUpperCase()}${lower.substring(1)}',
    };
  }

  Map<String, Object?> _errorBody(String code, String message) {
    return {
      'error': {
        'type': code,
        'message': message,
      },
    };
  }

  void _log(String message) {
    final timestamp = DateTime.now().toIso8601String();
    try {
      _logSink('$timestamp $message');
    } catch (_) {}
  }

  void _logCall(String message) {
    _log(message);
  }

  String _redactUri(Uri uri) {
    return uri.replace(userInfo: '', query: '').toString();
  }

  static void _defaultLogSink(String line) {
    final file = File(defaultLogPath);
    file.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
  }
}

class DeepSeekGatewayServer extends ModelGatewayServer {
  DeepSeekGatewayServer({
    required DeepSeekProviderSettings settings,
  }) : super(settings: settings);
}

typedef ToolbarStatusServer = DeepSeekGatewayServer;
