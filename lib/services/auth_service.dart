import 'dart:async';
import 'dart:convert';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class MaxUser {
  const MaxUser({
    required this.id,
    required this.name,
    required this.email,
    this.picture,
    this.betaTesterApproved = false,
  });

  final String id;
  final String name;
  final String email;
  final String? picture;
  final bool betaTesterApproved;

  factory MaxUser.fromJson(Map<String, dynamic> json) {
    return MaxUser(
      id: (json['sub'] ?? json['id'] ?? json['userId'] ?? json['user_id'] ?? '')
          .toString(),
      name: (json['name'] ??
              json['displayName'] ??
              json['username'] ??
              'MAX User')
          .toString(),
      email: (json['email'] ?? '').toString(),
      picture: (json['picture'] ?? json['avatarUrl'] ?? json['avatar_url'])
          ?.toString(),
      betaTesterApproved: json['betaTesterApproved'] == true ||
          json['beta_tester_approved'] == true ||
          json['betaStatus'] == 'approved',
    );
  }
}

/// Owns the native MAX Auth session.
///
/// Refresh is single-flight so simultaneous API calls cannot race a rotating
/// refresh token. The latest refresh token returned by MAX Auth is persisted
/// before another request can use the session.
class MaxAuthService {
  MaxAuthService._();

  static final instance = MaxAuthService._();

  static const _accessTokenKey = 'max_access_token';
  static const _refreshTokenKey = 'max_refresh_token';
  static const _expiryKey = 'max_access_token_expires_at';

  final FlutterAppAuth _appAuth = const FlutterAppAuth();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final http.Client _http = http.Client();

  String? _accessToken;
  String? _refreshToken;
  DateTime? _accessTokenExpiresAt;
  Future<bool>? _refreshInFlight;

  MaxUser? user;

  String? get accessToken => _accessToken;
  bool get isSignedIn => _accessToken != null && user != null;

  Future<void> initialize() async {
    _accessToken = await _storage.read(key: _accessTokenKey);
    _refreshToken = await _storage.read(key: _refreshTokenKey);

    final expiry = await _storage.read(key: _expiryKey);
    _accessTokenExpiresAt =
        expiry == null ? null : DateTime.tryParse(expiry)?.toUtc();

    try {
      if (_refreshToken != null && _tokenNeedsRefresh) {
        final refreshed = await refresh();
        if (!refreshed && !_hasUsableAccessToken) {
          await _clearSession();
          return;
        }
      }

      if (_hasUsableAccessToken) {
        await _loadUser();
      } else {
        await _clearSession();
      }
    } catch (_) {
      // A stale or revoked local session must not block the sign-in screen.
      await _clearSession();
    }
  }

  bool get _tokenNeedsRefresh {
    final expiry = _accessTokenExpiresAt;
    return _accessToken == null ||
        (expiry != null &&
            expiry.isBefore(DateTime.now().toUtc().add(
              const Duration(seconds: 60),
            )));
  }

  bool get _hasUsableAccessToken {
    if (_accessToken == null) return false;
    final expiry = _accessTokenExpiresAt;
    return expiry == null || expiry.isAfter(DateTime.now().toUtc());
  }

  Future<void> signIn() async {
    if (AppConfig.clientId.isEmpty) {
      throw Exception('The Max AI Android OAuth client ID is not configured.');
    }

    final result = await _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        AppConfig.clientId,
        AppConfig.redirectUri,
        serviceConfiguration: const AuthorizationServiceConfiguration(
          authorizationEndpoint: AppConfig.authorizationEndpoint,
          tokenEndpoint: AppConfig.tokenEndpoint,
        ),
        scopes: AppConfig.scopes,
        promptValues: const ['select_account'],
      ),
    );

    final accessToken = result?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw Exception('MAX Auth did not return an access token.');
    }

    await _storeTokens(
      accessToken: accessToken,
      refreshToken: result?.refreshToken,
      expiresAt: result?.accessTokenExpirationDateTime,
    );
    await _loadUser();
  }

  Future<String> requireAccessToken() async {
    if (!_tokenNeedsRefresh && _accessToken != null) {
      return _accessToken!;
    }

    if (await refresh() && _accessToken != null) {
      return _accessToken!;
    }

    if (_hasUsableAccessToken && _accessToken != null) {
      return _accessToken!;
    }

    throw Exception('Your MAX Account session has expired. Sign in again.');
  }

  Future<bool> refresh() {
    final activeRefresh = _refreshInFlight;
    if (activeRefresh != null) return activeRefresh;

    final operation = _refreshSession();
    _refreshInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_refreshInFlight, operation)) {
        _refreshInFlight = null;
      }
    });
  }

  Future<bool> _refreshSession() async {
    final refreshToken =
        _refreshToken ?? await _storage.read(key: _refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) return false;

    try {
      final result = await _appAuth.token(
        TokenRequest(
          AppConfig.clientId,
          AppConfig.redirectUri,
          refreshToken: refreshToken,
          serviceConfiguration: const AuthorizationServiceConfiguration(
            authorizationEndpoint: AppConfig.authorizationEndpoint,
            tokenEndpoint: AppConfig.tokenEndpoint,
          ),
          scopes: AppConfig.scopes,
        ),
      );

      final accessToken = result?.accessToken;
      if (accessToken == null || accessToken.isEmpty) return false;

      await _storeTokens(
        accessToken: accessToken,
        refreshToken: result?.refreshToken ?? refreshToken,
        expiresAt: result?.accessTokenExpirationDateTime,
      );
      await _loadUser();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _storeTokens({
    required String accessToken,
    String? refreshToken,
    DateTime? expiresAt,
  }) async {
    _accessToken = accessToken;
    await _storage.write(key: _accessTokenKey, value: accessToken);

    if (refreshToken != null && refreshToken.isNotEmpty) {
      _refreshToken = refreshToken;
      await _storage.write(key: _refreshTokenKey, value: refreshToken);
    }

    _accessTokenExpiresAt = expiresAt?.toUtc();
    if (_accessTokenExpiresAt != null) {
      await _storage.write(
        key: _expiryKey,
        value: _accessTokenExpiresAt!.toIso8601String(),
      );
    } else {
      await _storage.delete(key: _expiryKey);
    }
  }

  Future<void> _loadUser() async {
    final token = _accessToken;
    if (token == null) return;

    final response = await _http.get(
      Uri.parse(AppConfig.userInfoEndpoint),
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 20));

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }

    dynamic payload = decoded;
    if (decoded is Map) {
      final data = decoded['data'];
      if (data is Map && data['user'] is Map) {
        payload = data['user'];
      } else if (decoded['user'] is Map) {
        payload = decoded['user'];
      } else if (data is Map) {
        payload = data;
      }
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload is! Map) {
      throw Exception('MAX Auth could not verify this account.');
    }

    final parsed = MaxUser.fromJson(Map<String, dynamic>.from(payload));
    if (parsed.id.isEmpty) {
      throw Exception('MAX Auth returned an account without a user ID.');
    }
    user = parsed;
  }

  Future<void> signOut() async {
    final refreshToken = _refreshToken;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      try {
        await _http
            .post(
              Uri.parse(AppConfig.revokeEndpoint),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: {
                'token': refreshToken,
                'token_type_hint': 'refresh_token',
                'client_id': AppConfig.clientId,
              },
            )
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        // Local sign-out must still complete if the revocation endpoint is down.
      }
    }
    await _clearSession();
  }

  Future<void> _clearSession() async {
    _accessToken = null;
    _refreshToken = null;
    _accessTokenExpiresAt = null;
    user = null;

    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _expiryKey);
  }

  void dispose() => _http.close();
}
