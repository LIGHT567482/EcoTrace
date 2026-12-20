import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'offline.dart';

class Api {
  /// Production API — routed through the Vercel `/api` proxy because direct
  /// onrender.com access is unreliable on many networks. Falls back to the
  /// emulator host for local dev.
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://ecotrace-woad.vercel.app/api',
  );

  /// Render's free tier cold-starts can take ~45s. Any timeout below that
  /// makes a waking server look like a dead network ("you are offline").
  static const Duration requestTimeout = Duration(seconds: 60);
  static const Duration refreshTimeout = Duration(seconds: 60);
  static const Duration pingTimeout = Duration(seconds: 8);
  static const Duration pingWarmupTimeout = Duration(seconds: 60);

  String? _access;
  String? _refresh;
  SharedPreferences? _prefs;
  final OfflineStore offline = OfflineStore();

  bool _flushing = false;
  Timer? _syncTimer;
  final _syncDone = StreamController<void>.broadcast();

  /// Fires after each successful background sync flush.
  Stream<void> get onSynced => _syncDone.stream;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _access = _prefs?.getString('access');
    _refresh = _prefs?.getString('refresh');
    await offline.init();

    // Kick off an immediate flush of anything queued while last offline.
    unawaited(syncNow());
    // Periodic safety-net flush every 30s while app is alive.
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) => syncNow());
  }

  void dispose() {
    _syncTimer?.cancel();
    _syncDone.close();
  }

  bool get hasToken => _access != null;

  Future<void> saveTokens(String access, String refresh) async {
    _access = access;
    _refresh = refresh;
    await _prefs?.setString('access', access);
    await _prefs?.setString('refresh', refresh);
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    await _prefs?.remove('access');
    await _prefs?.remove('refresh');
    await _prefs?.remove('user');
  }

  Future<bool> _tryRefresh() async {
    if (_refresh == null) return false;
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/token/refresh/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': _refresh}),
      ).timeout(refreshTimeout);
      if (res.statusCode != 200) return false;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      await saveTokens(data['access'] as String, data['refresh'] as String);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// True when the device can reach the API right now.
  /// Probes the server health endpoint (root or under /api).
  ///
  /// Fast probes first (fail fast when the radio is genuinely down), then one
  /// patient probe: a cold Render instance can take ~45-60s to wake, and
  /// failing fast there is what used to paint the app "offline" while online.
  bool _pinging = false;

  Future<bool> ping() async {
    if (_pinging) return offline.online;
    _pinging = true;
    try {
      final health = Uri.parse('$baseUrl/health/');
      if (await _probe(health, pingTimeout)) {
        offline.setOnline(true);
        return true;
      }

      // Slow pass — a cold Render instance can take ~45-60s to wake.
      if (await _probe(health, pingWarmupTimeout)) {
        offline.setOnline(true);
        return true;
      }

      offline.setOnline(false);
      return false;
    } finally {
      _pinging = false;
    }
  }

  Future<bool> _probe(Uri uri, Duration timeout) async {
    try {
      final res = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      // The Vercel SPA fallback answers unknown paths with HTML 200.
      final type = (res.headers['content-type'] ?? '').toLowerCase();
      return type.contains('json');
    } catch (_) {
      return false;
    }
  }

  /// Flush queued offline mutations to the server, then refresh caches.
  Future<void> syncNow() async {
    if (_flushing) return;
    final pending = await offline.pendingMutations();
    if (pending.isEmpty) {
      // Still worth checking connectivity for the offline badge.
      await ping();
      return;
    }

    _flushing = true;
    await offline.setSyncing(true);
    try {
      // Connectivity probe first — skip flush if still offline.
      if (!await ping()) return;

      for (final m in List.of(pending)) {
        final id = m['id'] as String;
        final method = m['method'] as String;
        final path = m['path'] as String;
        final body = m['body'] as Map<String, dynamic>?;
        try {
          await _sendRaw(path, method: method, body: body);
          await offline.removeMutation(id);
        } on ApiException catch (e) {
          // Auth failures: retry after refresh once; else drop poison pills
          // that the server permanently rejects (4xx other than 401/408).
          if (e.status == 401) {
            if (await _tryRefresh()) {
              try {
                await _sendRaw(path, method: method, body: body);
                await offline.removeMutation(id);
              } on ApiException catch (e2) {
                if (e2.status >= 400 && e2.status < 500 && e2.status != 401) {
                  await offline.removeMutation(id);
                }
              }
            } else {
              break; // logged out — stop flushing
            }
          } else if (e.status >= 400 && e.status < 500 && e.status != 408) {
            await offline.removeMutation(id); // permanently rejected
          }
        } on SocketException {
          break; // went offline mid-flush
        } on TimeoutException {
          break;
        } catch (_) {
          // leave in queue for next attempt
          break;
        }
      }

      // Pull fresh server state so web dashboard actions appear here too.
      await offline.invalidatePrefix('/');
      _syncDone.add(null);
    } finally {
      _flushing = false;
      await offline.setSyncing(false);
    }
  }

  /// Main request entry used by every screen.
  ///
  /// * GET  → network first (cache on success), cache fallback when offline.
  /// * POST/PUT/PATCH/DELETE → network first; on network failure the call is
  ///   queued and an optimistic success is returned so the UI keeps working.
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final upper = method.toUpperCase();
    if (upper == 'GET') {
      return _get(path, auth: auth);
    }
    return _mutate(path, method: upper, body: body, auth: auth);
  }

  static bool _isConnectivityError(Object e) =>
      e is IOException ||
      e is TimeoutException ||
      e is http.ClientException ||
      (e is ApiException && e.status == 0);

  Future<dynamic> _get(String path, {required bool auth}) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final data = await _sendRaw(path, method: 'GET', auth: auth);
        offline.setOnline(true);
        await offline.cacheGet(path, data);
        // Successful network hit → opportunistic flush of anything queued.
        if (offline.pendingCount > 0) unawaited(syncNow());
        return data;
      } catch (e) {
        if (!_isConnectivityError(e)) rethrow; // real HTTP error (403/404/…)
        // First failure is often a cold Render instance: wake the API with a
        // patient probe, then retry once before falling back to cache.
        if (attempt == 0 && await ping()) continue;
        break;
      }
    }
    offline.setOnline(false);

    // Offline path: serve cache.
    final cached = await offline.getCached(path);
    if (cached != null) return cached;
    throw OfflineException();
  }

  Future<dynamic> _mutate(
    String path, {
    required String method,
    Map<String, dynamic>? body,
    required bool auth,
  }) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final data =
            await _sendRaw(path, method: method, body: body, auth: auth);
        offline.setOnline(true);
        // Drop stale cache for the affected collection so next GET is fresh.
        await offline.invalidatePrefix(_listPathFor(path));
        if (offline.pendingCount > 0) unawaited(syncNow());
        return data;
      } catch (e) {
        if (!_isConnectivityError(e)) rethrow; // real HTTP error
        // First failure is often a cold Render instance: wake the API with a
        // patient probe, then retry once before queueing as offline.
        if (attempt == 0 && await ping()) continue;
        break;
      }
    }
    offline.setOnline(false);

    // Offline → queue for automatic sync when connectivity returns.
    final tempId = await offline.enqueue(
      method: method,
      path: path,
      body: body,
    );
    return {
      '_offline': true,
      '_queued': true,
      'id': tempId,
      'detail': 'Saved offline. Will sync automatically.',
      ...?body,
    };
  }

  String _listPathFor(String path) {
    if (path.startsWith('/items')) return '/items';
    if (path.startsWith('/requests')) return '/requests';
    if (path.startsWith('/categories') || path.startsWith('/item-types')) {
      return '/categories';
    }
    if (path.startsWith('/dropoff')) return '/dropoff';
    if (path.startsWith('/wallet')) return '/wallet';
    if (path.startsWith('/users')) return '/users';
    if (path.startsWith('/redemptions')) return '/redemptions';
    if (path.startsWith('/auth/notifications')) return '/auth/notifications';
    return path;
  }

  Future<dynamic> _sendRaw(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (auth && _access != null) headers['Authorization'] = 'Bearer $_access';

    var res = await _send(uri, method, body, headers);
    if (res.statusCode == 401 && auth && _refresh != null) {
      if (await _tryRefresh()) {
        headers['Authorization'] = 'Bearer $_access';
        res = await _send(uri, method, body, headers);
      } else {
        await clear();
      }
    }

    if (res.statusCode == 204) return null;
    final dynamic data = _tryDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    // Non-JSON bodies (proxy/CDN HTML error pages) must surface as an HTTP
    // error, never as a raw FormatException in the UI.
    throw ApiException(res.statusCode, _messageOf(data, res));
  }

  /// JSON-decodes [raw], returning null when the body is empty or is not
  /// JSON (e.g. an HTML error page from a proxy).
  static dynamic _tryDecode(String raw) {
    if (raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<http.Response> _send(
    Uri uri,
    String method,
    Map<String, dynamic>? body,
    Map<String, String> headers,
  ) {
    final encoded = body == null ? null : jsonEncode(body);
    Future<http.Response> sendReq() {
      switch (method) {
        case 'POST':
          return http.post(uri, headers: headers, body: encoded);
        case 'PUT':
          return http.put(uri, headers: headers, body: encoded);
        case 'PATCH':
          return http.patch(uri, headers: headers, body: encoded);
        case 'DELETE':
          return http.delete(uri, headers: headers, body: encoded);
        default:
          return http.get(uri, headers: headers);
      }
    }

    return sendReq().timeout(requestTimeout);
  }

  String _messageOf(dynamic data, http.Response res) {
    if (data is Map<String, dynamic>) {
      if (data['detail'] != null) return data['detail'].toString();
      final parts = <String>[];
      data.forEach((k, v) {
        parts.add('$k: ${v is List ? v.join(', ') : v}');
      });
      return parts.join(' · ');
    }
    if (data != null) return data.toString();
    if (res.body.isEmpty) return 'Request failed (HTTP ${res.statusCode})';
    // Body was not JSON — most often an HTML error page from a proxy.
    return 'Server error (HTTP ${res.statusCode}). Please try again.';
  }
}

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);

  @override
  String toString() => message;
}
