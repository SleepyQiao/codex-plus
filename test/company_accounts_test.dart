import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/company_accounts.dart';
import 'package:follow_codex/codex_profile_config.dart';

void main() {
  test('company account store persists credentials and access token', () async {
    final tempDir = await Directory.systemTemp.createTemp('company_auth_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );

    await store.write(
      const CompanyAccountSession(
        email: 'admin@sub2api.local',
        password: 'lyld.888',
        accessToken: 'token-1',
      ),
    );

    final session = await store.read();

    expect(session.email, 'admin@sub2api.local');
    expect(session.password, 'lyld.888');
    expect(session.accessToken, 'token-1');
    expect(session.hasLogin, isTrue);
  });

  test('company account client logs in then fetches accounts with token',
      () async {
    final requests = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    unawaited(
      server.forEach((request) async {
        requests.add('${request.method} ${request.uri.path}');
        if (request.uri.path == '/api/v1/auth/login') {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          expect(body, {
            'email': 'admin@sub2api.local',
            'password': 'lyld.888',
          });
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {'access_token': 'token-1'},
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts') {
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-1');
          expect(request.uri.queryParameters['timezone'], 'Asia/Shanghai');
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {
                    'id': 1,
                    'name': 'Sub API',
                    'extra': {
                      'codex_5h_used_percent': 1,
                      'codex_5h_reset_after_seconds': 3600,
                    },
                    'concurrency': 20,
                    'current_concurrency': 4,
                  }
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/1/usage') {
          expect(request.method, 'GET');
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-1');
          expect(request.uri.queryParameters['timezone'], 'Asia/Shanghai');
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'codex_5h_used_percent': 12,
                'codex_5h_reset_after_seconds': 14340,
                'codex_7d_used_percent': 89,
                'codex_7d_reset_after_seconds': 432000,
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/today-stats/batch') {
          expect(request.method, 'POST');
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-1');
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          expect(body, {
            'account_ids': [1],
          });
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                '1': {
                  'requests': 507,
                  'tokens': 44500000,
                  'balance_a': 48.43,
                  'balance_u': 48.43,
                },
              },
            }),
          );
          await request.response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      }),
    );
    final tempDir =
        await Directory.systemTemp.createTemp('company_client_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );
    final client = CompanyAccountClient(store: store);

    final result = await client.loginAndFetchAccounts(
      settings: CompanyProviderSettings(
        baseUrl: 'http://127.0.0.1:${server.port}',
        bearerToken: '',
      ),
      email: 'admin@sub2api.local',
      password: 'lyld.888',
    );

    expect(requests, [
      'POST /api/v1/auth/login',
      'GET /api/v1/admin/accounts',
      'GET /api/v1/admin/accounts/1/usage',
      'POST /api/v1/admin/accounts/today-stats/batch',
      'GET /api/v1/keys',
    ]);
    expect(result.accounts.single.name, 'Sub API');
    expect(result.accounts.single.requests, 507);
    expect(result.accounts.single.tokens, 44500000);
    expect(result.accounts.single.balanceA, 48.43);
    expect(result.accounts.single.usageWindows[0].usagePercent, 12);
    expect(result.accounts.single.usageWindows[0].remaining, '3h 59m');
    expect(result.accounts.single.usageWindows[1].usagePercent, 89);
    expect((await store.read()).accessToken, 'token-1');
  });

  test('company account client logs in again when post-login fetch gets 401',
      () async {
    var loginCount = 0;
    var accountsCount = 0;
    final requests = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    unawaited(
      server.forEach((request) async {
        requests.add('${request.method} ${request.uri.path}');
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/v1/auth/login') {
          loginCount++;
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {'access_token': 'token-$loginCount'},
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts') {
          accountsCount++;
          if (accountsCount == 1) {
            expect(request.headers.value(HttpHeaders.authorizationHeader),
                'Bearer token-1');
            request.response.statusCode = 401;
            await request.response.close();
            return;
          }
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-2');
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {'id': 1, 'name': 'Sub API'},
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/1/usage') {
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-2');
          request.response.write(jsonEncode({'code': 0, 'data': {}}));
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/today-stats/batch') {
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-2');
          request.response.write(jsonEncode({'code': 0, 'data': {}}));
          await request.response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      }),
    );
    final tempDir =
        await Directory.systemTemp.createTemp('company_client_relogin_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );
    final client = CompanyAccountClient(store: store);

    final result = await client.loginAndFetchAccounts(
      settings: CompanyProviderSettings(
        baseUrl: 'http://127.0.0.1:${server.port}',
        bearerToken: '',
      ),
      email: 'admin@sub2api.local',
      password: 'lyld.888',
    );

    expect(requests, [
      'POST /api/v1/auth/login',
      'GET /api/v1/admin/accounts',
      'POST /api/v1/auth/login',
      'GET /api/v1/admin/accounts',
      'GET /api/v1/admin/accounts/1/usage',
      'POST /api/v1/admin/accounts/today-stats/batch',
      'GET /api/v1/keys',
    ]);
    expect(result.accounts.single.name, 'Sub API');
    expect((await store.read()).accessToken, 'token-2');
  });

  test('company account client clears saved token when login returns 401',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    unawaited(
      server.forEach((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/v1/auth/login') {
          request.response.statusCode = 401;
          request.response.write(jsonEncode({'code': 401}));
          await request.response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      }),
    );
    final tempDir =
        await Directory.systemTemp.createTemp('company_login_401_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );
    await store.write(
      const CompanyAccountSession(
        email: 'admin@sub2api.local',
        password: 'lyld.888',
        accessToken: 'stale-token',
      ),
    );
    final client = CompanyAccountClient(store: store);

    await expectLater(
      client.loginAndFetchAccounts(
        settings: CompanyProviderSettings(
          baseUrl: 'http://127.0.0.1:${server.port}',
          bearerToken: '',
        ),
        email: 'admin@sub2api.local',
        password: 'lyld.888',
      ),
      throwsA(isA<CompanyAccountException>()),
    );

    final session = await store.read();
    expect(session.email, 'admin@sub2api.local');
    expect(session.password, 'lyld.888');
    expect(session.accessToken, isEmpty);
    expect(session.hasLogin, isFalse);
  });

  test('company account client enriches today stats from items list by id',
      () async {
    final requests = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    unawaited(
      server.forEach((request) async {
        requests.add('${request.method} ${request.uri.path}');
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/v1/auth/login') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {'access_token': 'token-2'},
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {'id': 7, 'name': 'Sub API 7'},
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/7/usage') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'codex_5h_used_percent': 24,
                'codex_5h_reset_after_seconds': 11880,
                'codex_7d_used_percent': 92,
                'codex_7d_reset_after_seconds': 428400,
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/today-stats/batch') {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          expect(body, {
            'account_ids': [7],
          });
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {
                    'account_id': 7,
                    'total_requests': 11900,
                    'total_tokens': 1500000000,
                    'balance_a': 1983.60,
                    'balance_u': 1983.60,
                  },
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      }),
    );
    final tempDir =
        await Directory.systemTemp.createTemp('company_client_items_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );
    final client = CompanyAccountClient(store: store);

    final result = await client.loginAndFetchAccounts(
      settings: CompanyProviderSettings(
        baseUrl: 'http://127.0.0.1:${server.port}',
        bearerToken: '',
      ),
      email: 'admin@sub2api.local',
      password: 'lyld.888',
    );

    expect(requests, [
      'POST /api/v1/auth/login',
      'GET /api/v1/admin/accounts',
      'GET /api/v1/admin/accounts/7/usage',
      'POST /api/v1/admin/accounts/today-stats/batch',
      'GET /api/v1/keys',
    ]);
    expect(result.accounts.single.id, '7');
    expect(result.accounts.single.requests, 11900);
    expect(result.accounts.single.tokens, 1500000000);
    expect(result.accounts.single.balanceA, 1983.60);
    expect(result.accounts.single.balanceU, 1983.60);
    expect(result.accounts.single.usageWindows[0].usagePercent, 24);
    expect(result.accounts.single.usageWindows[0].remaining, '3h 18m');
    expect(result.accounts.single.usageWindows[1].usagePercent, 92);
    expect(result.accounts.single.usageWindows[1].remaining, '4d 23h');
  });

  test('company account client uses usage window stats for each quota window',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    unawaited(
      server.forEach((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/v1/auth/login') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {'access_token': 'token-3'},
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {'id': 1, 'name': 'codex pro'},
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/1/usage') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'five_hour': {
                  'utilization': 34,
                  'remaining_seconds': 10033,
                  'window_stats': {
                    'requests': 1401,
                    'tokens': 148085685,
                    'cost': 133.9361526,
                    'standard_cost': 133.9361526,
                    'user_cost': 133.9361526,
                  },
                },
                'seven_day': {
                  'utilization': 92,
                  'remaining_seconds': 427952,
                  'window_stats': {
                    'requests': 13221,
                    'tokens': 1618099526,
                    'cost': 2069.10500545,
                    'standard_cost': 2069.10500545,
                    'user_cost': 2069.10500545,
                  },
                },
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/today-stats/batch') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'stats': {
                  '1': {
                    'requests': 1935,
                    'tokens': 221758135,
                    'cost': 233.2344146,
                    'standard_cost': 233.2344146,
                    'user_cost': 233.2344146,
                  },
                },
              },
            }),
          );
          await request.response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      }),
    );
    final tempDir =
        await Directory.systemTemp.createTemp('company_client_usage_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );
    final client = CompanyAccountClient(store: store);

    final result = await client.loginAndFetchAccounts(
      settings: CompanyProviderSettings(
        baseUrl: 'http://127.0.0.1:${server.port}',
        bearerToken: '',
      ),
      email: 'admin@sub2api.local',
      password: 'lyld.888',
    );

    final account = result.accounts.single;
    expect(account.requests, 1935);
    expect(account.tokens, 221758135);
    expect(account.balanceA, 233.2344146);
    expect(account.balanceU, 233.2344146);
    expect(account.usageWindows[0].label, '5h');
    expect(account.usageWindows[0].usagePercent, 34);
    expect(account.usageWindows[0].remaining, '2h 47m');
    expect(account.usageWindows[0].requests, 1401);
    expect(account.usageWindows[0].tokens, 148085685);
    expect(account.usageWindows[0].balanceA, 133.9361526);
    expect(account.usageWindows[0].balanceU, 133.9361526);
    expect(account.usageWindows[1].label, '7d');
    expect(account.usageWindows[1].usagePercent, 92);
    expect(account.usageWindows[1].remaining, '4d 22h');
    expect(account.usageWindows[1].requests, 13221);
    expect(account.usageWindows[1].tokens, 1618099526);
    expect(account.usageWindows[1].balanceA, 2069.10500545);
    expect(account.usageWindows[1].balanceU, 2069.10500545);
  });

  test('company usage ranking formats last used time as relative Chinese text',
      () {
    final now = DateTime(2026, 7, 3, 20);

    expect(
      CompanyUsageRankingEntry.formatLastUsedAt(
        now.subtract(const Duration(seconds: 30)).toIso8601String(),
        now: now,
      ),
      '1 分钟前',
    );
    expect(
      CompanyUsageRankingEntry.formatLastUsedAt(
        now.subtract(const Duration(minutes: 45)).toIso8601String(),
        now: now,
      ),
      '45 分钟前',
    );
    expect(
      CompanyUsageRankingEntry.formatLastUsedAt(
        now.subtract(const Duration(hours: 3)).toIso8601String(),
        now: now,
      ),
      '3 小时前',
    );
    expect(
      CompanyUsageRankingEntry.formatLastUsedAt(
        DateTime(2026, 7, 2, 18).toIso8601String(),
        now: now,
      ),
      '昨天',
    );
    expect(
      CompanyUsageRankingEntry.formatLastUsedAt(
        now.subtract(const Duration(days: 3)).toIso8601String(),
        now: now,
      ),
      '3 天前',
    );
  });

  test('company account client fetches usage ranking from api key dashboard',
      () async {
    final requests = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    unawaited(
      server.forEach((request) async {
        requests.add('${request.method} ${request.uri.path}');
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/v1/auth/login') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {'access_token': 'token-ranking'},
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts') {
          request.response.write(
            jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {'id': 1, 'name': 'Sub API'},
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/1/usage') {
          request.response.write(jsonEncode({'code': 0, 'data': {}}));
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/admin/accounts/today-stats/batch') {
          request.response.write(jsonEncode({'code': 0, 'data': {}}));
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/keys') {
          expect(request.method, 'GET');
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-ranking');
          expect(request.uri.queryParameters, {
            'page': '1',
            'page_size': '100',
            'sort_by': 'created_at',
            'sort_order': 'desc',
            'timezone': 'Asia/Shanghai',
          });
          request.response.write(
            jsonEncode({
              'code': 0,
              'message': 'success',
              'data': {
                'items': [
                  {
                    'id': 23,
                    'name': 'low-cost',
                    'last_used_at': '18m ago',
                  },
                  {
                    'id': 22,
                    'name': 'top-cost',
                    'last_used_label': 'stale label',
                    'last_used_at': '2m ago',
                  },
                  {
                    'id': 21,
                    'name': 'middle-cost',
                    'last_used_at': '1h ago',
                  },
                ],
              },
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path == '/api/v1/usage/dashboard/api-keys-usage') {
          expect(request.method, 'POST');
          expect(request.headers.value(HttpHeaders.authorizationHeader),
              'Bearer token-ranking');
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          expect(body, {
            'api_key_ids': [23, 22, 21],
          });
          request.response.write(
            jsonEncode({
              'code': 0,
              'message': 'success',
              'data': {
                'stats': {
                  '23': {
                    'api_key_id': 23,
                    'today_actual_cost': 1.25,
                    'total_actual_cost': 9.5,
                  },
                  '22': {
                    'api_key_id': 22,
                    'today_actual_cost': 8.5,
                    'total_actual_cost': 65.74787345,
                  },
                  '21': {
                    'api_key_id': 21,
                    'today_actual_cost': 3,
                    'total_actual_cost': 12.25,
                  },
                },
              },
            }),
          );
          await request.response.close();
          return;
        }
        request.response.statusCode = 404;
        await request.response.close();
      }),
    );
    final tempDir =
        await Directory.systemTemp.createTemp('company_ranking_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final store = CompanyAccountStore(
      configPath: '${tempDir.path}/company-account.json',
    );
    final client = CompanyAccountClient(store: store);

    final result = await client.loginAndFetchAccounts(
      settings: CompanyProviderSettings(
        baseUrl: 'http://127.0.0.1:${server.port}',
        bearerToken: '',
      ),
      email: 'admin@sub2api.local',
      password: 'lyld.888',
    );

    expect(requests, [
      'POST /api/v1/auth/login',
      'GET /api/v1/admin/accounts',
      'GET /api/v1/admin/accounts/1/usage',
      'POST /api/v1/admin/accounts/today-stats/batch',
      'GET /api/v1/keys',
      'POST /api/v1/usage/dashboard/api-keys-usage',
    ]);
    expect(result.usageRanking.map((entry) => entry.apiKeyId),
        ['22', '21', '23']);
    expect(result.usageRanking.first.name, 'top-cost');
    expect(result.usageRanking.first.todayActualCost, 8.5);
    expect(result.usageRanking.first.totalActualCost, 65.74787345);
    expect(result.usageRanking.first.lastUsedLabel, '2m ago');
  });

  test('company account parses codex usage windows from admin payload', () {
    final account = CompanyAccount.fromJson({
      'id': 1,
      'name': 'codex pro 618',
      'credentials': {
        'email': 'blueeagle618@protonmail.com',
      },
      'extra': {
        'codex_5h_reset_after_seconds': 16076,
        'codex_5h_used_percent': 2,
        'codex_7d_reset_after_seconds': 433994,
        'codex_7d_used_percent': 87,
      },
      'concurrency': 20,
      'current_concurrency': 4,
    });

    expect(account.name, 'codex pro 618');
    expect(account.email, 'blueeagle618@protonmail.com');
    expect(account.concurrencyLabel, '4/20');
    expect(account.usageWindows, hasLength(2));
    expect(account.usageWindows[0].label, '5h');
    expect(account.usageWindows[0].usagePercent, 2);
    expect(account.usageWindows[0].remaining, '4h 27m');
    expect(account.usageWindows[1].label, '7d');
    expect(account.usageWindows[1].usagePercent, 87);
    expect(account.usageWindows[1].remaining, '5d 0h');
  });
}
