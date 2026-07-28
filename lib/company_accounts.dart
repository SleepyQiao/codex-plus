import 'dart:convert';
import 'dart:io';

import 'codex_profile_config.dart';
import 'codex_theme.dart';

class CompanyAccountSession {
  const CompanyAccountSession({
    required this.email,
    required this.password,
    this.accessToken = '',
  });

  static const empty = CompanyAccountSession(email: '', password: '');

  final String email;
  final String password;
  final String accessToken;

  bool get hasCredentials => email.trim().isNotEmpty && password.isNotEmpty;
  bool get hasLogin => hasCredentials && accessToken.trim().isNotEmpty;

  CompanyAccountSession copyWith({
    String? email,
    String? password,
    String? accessToken,
  }) {
    return CompanyAccountSession(
      email: email ?? this.email,
      password: password ?? this.password,
      accessToken: accessToken ?? this.accessToken,
    );
  }
}

class CompanyAccount {
  const CompanyAccount({
    required this.id,
    required this.name,
    required this.requests,
    required this.tokens,
    required this.balanceA,
    required this.balanceU,
    required this.window,
    required this.usagePercent,
    required this.remaining,
    this.email = '',
    this.currentConcurrency = 0,
    this.concurrency = 0,
    this.usageWindows = const [],
  });

  final String id;
  final String name;
  final int requests;
  final int tokens;
  final double balanceA;
  final double balanceU;
  final String window;
  final int usagePercent;
  final String remaining;
  final String email;
  final int currentConcurrency;
  final int concurrency;
  final List<CompanyUsageWindow> usageWindows;

  String get concurrencyLabel {
    if (concurrency <= 0) {
      return '';
    }
    return '$currentConcurrency/$concurrency';
  }

  factory CompanyAccount.fromJson(Map<String, Object?> json) {
    final credentials = json['credentials'];
    final credentialsMap = credentials is Map
        ? credentials.cast<String, Object?>()
        : const <String, Object?>{};
    final extra = json['extra'];
    final extraMap = extra is Map
        ? extra.cast<String, Object?>()
        : const <String, Object?>{};
    return CompanyAccount(
      id: _string(json, ['id', 'account_id', 'email', 'name'], fallback: '-'),
      name: _string(json, ['name', 'email', 'account', 'id'], fallback: '-'),
      requests: _int(json, ['requests', 'request_count', 'req_count']),
      tokens: _int(json, ['tokens', 'token_count', 'total_tokens']),
      balanceA: _double(json, ['balance_a', 'a_balance', 'amount_a']),
      balanceU: _double(json, ['balance_u', 'u_balance', 'amount_u']),
      window:
          _string(json, ['window', 'quota_window', 'duration'], fallback: '-'),
      usagePercent: _int(json, ['usage_percent', 'percent', 'usage_rate']),
      remaining: _string(json, ['remaining', 'remaining_time', 'reset_after']),
      email: _string(
        credentialsMap,
        ['email'],
        fallback: _string(extraMap, ['email']),
      ),
      currentConcurrency: _int(json, ['current_concurrency']),
      concurrency: _int(json, ['concurrency']),
      usageWindows: usageWindowsFromData(extraMap),
    );
  }

  CompanyAccount copyWithEnrichment({
    int? requests,
    int? tokens,
    double? balanceA,
    double? balanceU,
    List<CompanyUsageWindow>? usageWindows,
  }) {
    return CompanyAccount(
      id: id,
      name: name,
      requests: requests ?? this.requests,
      tokens: tokens ?? this.tokens,
      balanceA: balanceA ?? this.balanceA,
      balanceU: balanceU ?? this.balanceU,
      window: window,
      usagePercent: usagePercent,
      remaining: remaining,
      email: email,
      currentConcurrency: currentConcurrency,
      concurrency: concurrency,
      usageWindows: usageWindows ?? this.usageWindows,
    );
  }

  static List<CompanyUsageWindow> usageWindowsFromData(
    Map<String, Object?> extra,
  ) {
    final windows = <CompanyUsageWindow>[];
    void addStructuredWindow(String label, String key) {
      final value = extra[key];
      if (value is! Map) {
        return;
      }
      final map = value.cast<String, Object?>();
      final stats = map['window_stats'];
      final statsMap = stats is Map
          ? stats.cast<String, Object?>()
          : const <String, Object?>{};
      final percent = _int(map, ['utilization', 'usage_percent', 'percent']);
      final seconds = _int(map, ['remaining_seconds', 'reset_after_seconds']);
      if (percent == 0 && seconds == 0 && statsMap.isEmpty) {
        return;
      }
      windows.add(
        CompanyUsageWindow(
          label: label,
          usagePercent: percent,
          remaining: _formatSeconds(seconds),
          requests:
              _int(statsMap, ['requests', 'request_count', 'total_requests']),
          tokens: _int(statsMap, ['tokens', 'token_count', 'total_tokens']),
          balanceA: _double(
            statsMap,
            ['standard_cost', 'balance_a', 'a_balance', 'cost'],
          ),
          balanceU: _double(
            statsMap,
            ['user_cost', 'balance_u', 'u_balance', 'cost'],
          ),
        ),
      );
    }

    addStructuredWindow('5h', 'five_hour');
    addStructuredWindow('7d', 'seven_day');
    if (windows.isNotEmpty) {
      return List.unmodifiable(windows);
    }

    void addWindow(String label, String prefix) {
      final percent = _int(extra, ['${prefix}_used_percent']);
      final seconds = _int(extra, ['${prefix}_reset_after_seconds']);
      if (percent == 0 && seconds == 0) {
        return;
      }
      windows.add(
        CompanyUsageWindow(
          label: label,
          usagePercent: percent,
          remaining: _formatSeconds(seconds),
        ),
      );
    }

    addWindow('5h', 'codex_5h');
    addWindow('7d', 'codex_7d');
    return List.unmodifiable(windows);
  }

  static String _formatSeconds(int seconds) {
    if (seconds <= 0) {
      return '0m';
    }
    final duration = Duration(seconds: seconds);
    final days = duration.inDays;
    if (days > 0) {
      return '${days}d ${duration.inHours.remainder(24)}h';
    }
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }

  static String _string(
    Map<String, Object?> json,
    List<String> keys, {
    String fallback = '',
  }) {
    for (final key in keys) {
      final value = json[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return fallback;
  }

  static int _int(Map<String, Object?> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is num) {
        return value.round();
      }
      final parsed = int.tryParse(value?.toString() ?? '');
      if (parsed != null) {
        return parsed;
      }
    }
    return 0;
  }

  static double _double(Map<String, Object?> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is num) {
        return value.toDouble();
      }
      final parsed = double.tryParse(value?.toString() ?? '');
      if (parsed != null) {
        return parsed;
      }
    }
    return 0;
  }
}

class CompanyUsageWindow {
  const CompanyUsageWindow({
    required this.label,
    required this.usagePercent,
    required this.remaining,
    this.requests,
    this.tokens,
    this.balanceA,
    this.balanceU,
  });

  final String label;
  final int usagePercent;
  final String remaining;
  final int? requests;
  final int? tokens;
  final double? balanceA;
  final double? balanceU;
}

class CompanyUsageRankingEntry {
  const CompanyUsageRankingEntry({
    required this.apiKeyId,
    required this.name,
    required this.todayActualCost,
    required this.totalActualCost,
    this.lastUsedLabel = '--',
  });

  final String apiKeyId;
  final String name;
  final double todayActualCost;
  final double totalActualCost;
  final String lastUsedLabel;

  static String formatLastUsedAt(String value, {DateTime? now}) {
    final text = value.trim();
    if (text.isEmpty) {
      return '--';
    }
    final parsed = DateTime.tryParse(text);
    if (parsed == null) {
      return text;
    }
    final current = now ?? DateTime.now();
    final localUsedAt = parsed.toLocal();
    final localNow = current.toLocal();
    final elapsed = localNow.difference(localUsedAt);
    if (elapsed.isNegative) {
      return '1 分钟前';
    }
    if (elapsed.inSeconds <= 120) {
      return '1 分钟前';
    }
    if (elapsed.inMinutes < 60) {
      return '${elapsed.inMinutes} 分钟前';
    }
    if (elapsed.inHours < 24) {
      return '${elapsed.inHours} 小时前';
    }
    if (elapsed.inHours < 48 && _isYesterday(localUsedAt, localNow)) {
      return '昨天';
    }
    final days = elapsed.inDays <= 0 ? 1 : elapsed.inDays;
    return '$days 天前';
  }

  static bool _isYesterday(DateTime usedAt, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final usedDate = DateTime(usedAt.year, usedAt.month, usedAt.day);
    return usedDate == yesterday;
  }
}

class _ApiKeySummary {
  const _ApiKeySummary({
    required this.id,
    required this.name,
    required this.lastUsedLabel,
  });

  final String id;
  final String name;
  final String lastUsedLabel;

  factory _ApiKeySummary.fromJson(Map<String, Object?> json) {
    final id = CompanyAccount._string(json, ['id', 'api_key_id']);
    return _ApiKeySummary(
      id: id,
      name: CompanyAccount._string(
        json,
        ['name', 'key_name', 'label', 'description', 'id'],
        fallback: id,
      ),
      lastUsedLabel: CompanyUsageRankingEntry.formatLastUsedAt(
        CompanyAccount._string(
          json,
          [
            'last_used_at',
            'last_used_label',
            'last_used_time',
            'last_used',
          ],
          fallback: '--',
        ),
      ),
    );
  }
}

class _TodayAccountStats {
  const _TodayAccountStats({
    required this.requests,
    required this.tokens,
    required this.balanceA,
    required this.balanceU,
  });

  final int requests;
  final int tokens;
  final double balanceA;
  final double balanceU;

  factory _TodayAccountStats.fromJson(Map<String, Object?> json) {
    return _TodayAccountStats(
      requests: CompanyAccount._int(
        json,
        ['requests', 'request_count', 'req_count', 'total_requests'],
      ),
      tokens: CompanyAccount._int(
        json,
        ['tokens', 'token_count', 'total_tokens'],
      ),
      balanceA: CompanyAccount._double(json,
          ['standard_cost', 'balance_a', 'a_balance', 'amount_a', 'cost']),
      balanceU: CompanyAccount._double(
          json, ['user_cost', 'balance_u', 'u_balance', 'amount_u', 'cost']),
    );
  }
}

class CompanyAccountsResult {
  const CompanyAccountsResult({
    required this.session,
    required this.accounts,
    this.usageRanking = const [],
  });

  final CompanyAccountSession session;
  final List<CompanyAccount> accounts;
  final List<CompanyUsageRankingEntry> usageRanking;
}

class CompanyAccountStore {
  CompanyAccountStore({String? configPath})
      : configPath = configPath ??
            '${File(CodexThemeReader.resolveDefaultConfigPath(Platform.environment)).parent.path}${Platform.pathSeparator}company-account.json';

  final String configPath;

  Future<CompanyAccountSession> read() async {
    final file = File(configPath);
    if (!await file.exists()) {
      return CompanyAccountSession.empty;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return CompanyAccountSession.empty;
      }
      return CompanyAccountSession(
        email: decoded['email']?.toString() ?? '',
        password: decoded['password']?.toString() ?? '',
        accessToken: decoded['access_token']?.toString() ?? '',
      );
    } catch (_) {
      return CompanyAccountSession.empty;
    }
  }

  Future<void> write(CompanyAccountSession session) async {
    final file = File(configPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'email': session.email,
        'password': session.password,
        'access_token': session.accessToken,
      }),
    );
  }
}

class CompanyAccountClient {
  CompanyAccountClient({
    required this.store,
    HttpClient? httpClient,
  }) : _httpClient = httpClient ?? HttpClient();

  final CompanyAccountStore store;
  final HttpClient _httpClient;

  Future<CompanyAccountsResult> loginAndFetchAccounts({
    required CompanyProviderSettings settings,
    required String email,
    required String password,
  }) async {
    var session = await _login(
      settings: settings,
      email: email,
      password: password,
    );
    List<CompanyAccount> accounts;
    List<CompanyUsageRankingEntry> usageRanking;
    try {
      accounts = await _fetchAccounts(settings, session.accessToken);
      usageRanking = await _fetchUsageRanking(settings, session.accessToken);
    } on _UnauthorizedCompanyRequest {
      session = await _login(
        settings: settings,
        email: email,
        password: password,
      );
      accounts = await _fetchAccounts(settings, session.accessToken);
      usageRanking = await _fetchUsageRanking(settings, session.accessToken);
    }
    return CompanyAccountsResult(
      session: session,
      accounts: accounts,
      usageRanking: usageRanking,
    );
  }

  Future<CompanyAccountsResult> fetchAccounts({
    required CompanyProviderSettings settings,
  }) async {
    final current = await store.read();
    if (!current.hasLogin) {
      return CompanyAccountsResult(session: current, accounts: const []);
    }
    try {
      final accounts = await _fetchAccounts(settings, current.accessToken);
      final usageRanking =
          await _fetchUsageRanking(settings, current.accessToken);
      return CompanyAccountsResult(
        session: current,
        accounts: accounts,
        usageRanking: usageRanking,
      );
    } on _UnauthorizedCompanyRequest {
      if (!current.hasCredentials) {
        return CompanyAccountsResult(session: current, accounts: const []);
      }
      return loginAndFetchAccounts(
        settings: settings,
        email: current.email,
        password: current.password,
      );
    }
  }

  Future<CompanyAccountSession> _login({
    required CompanyProviderSettings settings,
    required String email,
    required String password,
  }) async {
    final request = await _httpClient.postUrl(
      _resolve(settings.baseUrl, '/api/v1/auth/login'),
    );
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'email': email, 'password': password}));
    final response = await request.close();
    final decoded = await _decodeJson(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401 || response.statusCode == 403) {
        await store.write(
          CompanyAccountSession(email: email, password: password),
        );
      }
      throw CompanyAccountException(
          'Login failed: HTTP ${response.statusCode}');
    }
    final code = decoded['code'];
    if (code != null && code.toString() != '0') {
      throw CompanyAccountException('Login failed: code=$code');
    }
    final data = decoded['data'];
    final accessToken = data is Map ? data['access_token']?.toString() : null;
    if (accessToken == null || accessToken.isEmpty) {
      throw const CompanyAccountException('Login failed: missing token');
    }
    final session = CompanyAccountSession(
      email: email,
      password: password,
      accessToken: accessToken,
    );
    await store.write(session);
    return session;
  }

  Future<List<CompanyAccount>> _fetchAccounts(
    CompanyProviderSettings settings,
    String token,
  ) async {
    final uri = _resolve(
      settings.baseUrl,
      '/api/v1/admin/accounts',
      queryParameters: const {
        'page': '1',
        'page_size': '20',
        'platform': '',
        'type': '',
        'status': '',
        'privacy_mode': '',
        'group': '',
        'search': '',
        'sort_by': 'schedulable',
        'sort_order': 'desc',
        'timezone': 'Asia/Shanghai',
      },
    );
    final request = await _httpClient.getUrl(uri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close();
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const _UnauthorizedCompanyRequest();
    }
    final decoded = await _decodeJson(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CompanyAccountException(
        'Accounts failed: HTTP ${response.statusCode}',
      );
    }
    final items = _extractItems(decoded);
    final accounts = [
      for (final item in items)
        if (item is Map) CompanyAccount.fromJson(item.cast<String, Object?>()),
    ];
    return _enrichAccounts(settings, token, accounts);
  }

  Future<List<CompanyUsageRankingEntry>> _fetchUsageRanking(
    CompanyProviderSettings settings,
    String token,
  ) async {
    final keys = await _fetchApiKeys(settings, token);
    if (keys.isEmpty) {
      return const [];
    }
    final request = await _httpClient.postUrl(
      _resolve(settings.baseUrl, '/api/v1/usage/dashboard/api-keys-usage'),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'api_key_ids': [
        for (final key in keys) int.tryParse(key.id) ?? key.id,
      ],
    }));
    final response = await request.close();
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const _UnauthorizedCompanyRequest();
    }
    final decoded = await _decodeJson(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const [];
    }
    final data = decoded['data'];
    final dataMap = data is Map
        ? data.cast<String, Object?>()
        : const <String, Object?>{};
    final stats = dataMap['stats'];
    final statsMap = stats is Map
        ? stats.cast<String, Object?>()
        : const <String, Object?>{};
    final keysById = {
      for (final key in keys) key.id: key,
    };
    final entries = <CompanyUsageRankingEntry>[];
    for (final value in statsMap.values) {
      if (value is! Map) {
        continue;
      }
      final stat = value.cast<String, Object?>();
      final id = CompanyAccount._string(stat, ['api_key_id', 'id']);
      final key = keysById[id];
      entries.add(
        CompanyUsageRankingEntry(
          apiKeyId: id,
          name: key?.name ?? id,
          todayActualCost:
              CompanyAccount._double(stat, ['today_actual_cost']),
          totalActualCost:
              CompanyAccount._double(stat, ['total_actual_cost']),
          lastUsedLabel: key?.lastUsedLabel ?? '--',
        ),
      );
    }
    entries.sort((a, b) {
      final costOrder = b.todayActualCost.compareTo(a.todayActualCost);
      if (costOrder != 0) {
        return costOrder;
      }
      return a.name.compareTo(b.name);
    });
    return List.unmodifiable(entries);
  }

  Future<List<_ApiKeySummary>> _fetchApiKeys(
    CompanyProviderSettings settings,
    String token,
  ) async {
    final request = await _httpClient.getUrl(
      _resolve(
        settings.baseUrl,
        '/api/v1/keys',
        queryParameters: const {
          'page': '1',
          'page_size': '100',
          'sort_by': 'created_at',
          'sort_order': 'desc',
          'timezone': 'Asia/Shanghai',
        },
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close();
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const _UnauthorizedCompanyRequest();
    }
    final decoded = await _decodeJson(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const [];
    }
    return [
      for (final item in _extractItems(decoded))
        if (item is Map)
          _ApiKeySummary.fromJson(item.cast<String, Object?>()),
    ].where((key) => key.id.isNotEmpty).toList(growable: false);
  }

  Future<List<CompanyAccount>> _enrichAccounts(
    CompanyProviderSettings settings,
    String token,
    List<CompanyAccount> accounts,
  ) async {
    if (accounts.isEmpty) {
      return accounts;
    }
    final ids = accounts.map((account) => account.id).toList();
    final usageById = <String, List<CompanyUsageWindow>>{};
    for (final id in ids) {
      usageById[id] = await _fetchAccountUsage(settings, token, id);
    }
    final statsById = await _fetchTodayStats(settings, token, ids);
    return [
      for (final account in accounts)
        account.copyWithEnrichment(
          usageWindows: usageById[account.id]?.isNotEmpty == true
              ? usageById[account.id]
              : null,
          requests: statsById[account.id]?.requests,
          tokens: statsById[account.id]?.tokens,
          balanceA: statsById[account.id]?.balanceA,
          balanceU: statsById[account.id]?.balanceU,
        ),
    ];
  }

  Future<List<CompanyUsageWindow>> _fetchAccountUsage(
    CompanyProviderSettings settings,
    String token,
    String id,
  ) async {
    final request = await _httpClient.getUrl(
      _resolve(
        settings.baseUrl,
        '/api/v1/admin/accounts/$id/usage',
        queryParameters: const {'timezone': 'Asia/Shanghai'},
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close();
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const _UnauthorizedCompanyRequest();
    }
    final decoded = await _decodeJson(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const [];
    }
    final data = decoded['data'];
    final source = data is Map ? data.cast<String, Object?>() : decoded;
    return CompanyAccount.usageWindowsFromData(source);
  }

  Future<Map<String, _TodayAccountStats>> _fetchTodayStats(
    CompanyProviderSettings settings,
    String token,
    List<String> ids,
  ) async {
    final request = await _httpClient.postUrl(
      _resolve(settings.baseUrl, '/api/v1/admin/accounts/today-stats/batch'),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({
      'account_ids': ids.map((id) => int.tryParse(id) ?? id).toList(),
    }));
    final response = await request.close();
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const _UnauthorizedCompanyRequest();
    }
    final decoded = await _decodeJson(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const {};
    }
    final result = <String, _TodayAccountStats>{};
    void scan(Object? source, [Object? key]) {
      if (source is List) {
        for (final item in source) {
          scan(item);
        }
        return;
      }
      if (source is! Map) {
        return;
      }
      final map = source.cast<String, Object?>();
      final id = _statsEntryId(key, map);
      if (id.isNotEmpty && _looksLikeTodayStats(map)) {
        result[id] = _TodayAccountStats.fromJson(map);
        return;
      }
      source.forEach((childKey, childValue) {
        scan(childValue, childKey);
      });
    }

    scan(decoded['data'] ?? decoded);
    return result;
  }

  String _statsEntryId(Object? key, Map<String, Object?> json) {
    for (final field in const ['account_id', 'accountId', 'id']) {
      final value = json[field];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    if (key is int) {
      return key.toString();
    }
    final keyText = key?.toString() ?? '';
    return int.tryParse(keyText) == null ? '' : keyText;
  }

  bool _looksLikeTodayStats(Map<String, Object?> json) {
    const fields = [
      'requests',
      'request_count',
      'req_count',
      'total_requests',
      'tokens',
      'token_count',
      'total_tokens',
      'balance_a',
      'a_balance',
      'amount_a',
      'balance_u',
      'u_balance',
      'amount_u',
      'cost',
      'standard_cost',
      'user_cost',
    ];
    return fields.any(json.containsKey);
  }

  Future<Map<String, Object?>> _decodeJson(HttpClientResponse response) async {
    final text = await utf8.decoder.bind(response).join();
    if (text.trim().isEmpty) {
      return <String, Object?>{};
    }
    final decoded = jsonDecode(text);
    if (decoded is Map<String, Object?>) {
      return decoded;
    }
    if (decoded is Map) {
      return decoded.cast<String, Object?>();
    }
    return <String, Object?>{};
  }

  List<Object?> _extractItems(Map<String, Object?> decoded) {
    final data = decoded['data'];
    if (data is List) {
      return data;
    }
    if (data is Map) {
      final items = data['items'] ?? data['list'] ?? data['data'];
      if (items is List) {
        return items;
      }
    }
    final items = decoded['items'];
    return items is List ? items : const [];
  }

  Uri _resolve(
    String baseUrl,
    String path, {
    Map<String, String>? queryParameters,
  }) {
    final base = Uri.parse(baseUrl);
    final normalizedBasePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(
      path: '$normalizedBasePath$path',
      queryParameters: queryParameters,
    );
  }
}

class CompanyAccountException implements Exception {
  const CompanyAccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _UnauthorizedCompanyRequest implements Exception {
  const _UnauthorizedCompanyRequest();
}
