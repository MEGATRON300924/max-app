import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class MaxAuthException implements Exception {
  const MaxAuthException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

bool _isInvalidRefreshGrant(Object error) {
  final message = error.toString().toLowerCase();
  return message.contains('invalid_grant') ||
      message.contains('invalid refresh token') ||
      RegExp(r'refresh token.{0,20}(invalid|expired)').hasMatch(message);
}

class MaxUser {
  const MaxUser({
    required this.id,
    required this.name,
    required this.email,
    this.picture,
    this.betaTesterApproved = false,
    this.schoolAccess = false,
  });

  final String id;
  final String name;
  final String email;
  final String? picture;
  final bool betaTesterApproved;
  final bool schoolAccess;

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
      // Fail closed: only explicit MAX Auth entitlement claims enable Schools.
      schoolAccess: json['schoolAccess'] == true ||
          json['school_access'] == true ||
          json['isSchoolMember'] == true ||
          json['is_school_member'] == true ||
          json['schoolPlanActive'] == true ||
          json['school_plan_active'] == true,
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

  /// Bumped whenever the signed-in state may have changed so the UI can
  /// switch between the guest experience and the signed-in experience.
  final ValueNotifier<int> changes = ValueNotifier<int>(0);
  void _notifyChanged() => changes.value++;

  String? get accessToken => _accessToken;
  bool get isSignedIn => _accessToken != null && user != null;

  Future<void> initialize() async {
    try {
      await _initializeInternal();
    } finally {
      _notifyChanged();
    }
  }

  Future<void> _initializeInternal() async {
    try {
      _accessToken = await _storage.read(key: _accessTokenKey);
      _refreshToken = await _storage.read(key: _refreshTokenKey);
      final expiry = await _storage.read(key: _expiryKey);
      _accessTokenExpiresAt =
          expiry == null ? null : DateTime.tryParse(expiry)?.toUtc();
    } catch (_) {
      // Secure-storage or device errors should not erase a persisted session.
      return;
    }

    if (_accessToken == null && _refreshToken == null) return;

    if (_tokenNeedsRefresh) {
      try {
        final refreshed = await refresh();
        if (!refreshed && !_hasUsableAccessToken) {
          await _clearSession();
          return;
        }
      } catch (_) {
        // Keep credentials when the token endpoint is temporarily unreachable.
        if (!_hasUsableAccessToken) return;
      }
    }

    if (!_hasUsableAccessToken) {
      await _clearSession();
      return;
    }

    try {
      await _loadUser();
    } catch (error) {
      if (error is MaxAuthException && error.statusCode == 401) {
        await _clearSession();
      }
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
    try {
      await _signInInternal();
    } finally {
      _notifyChanged();
    }
  }

  Future<void> _signInInternal() async {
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
    try {
      await _loadUser();
    } catch (error) {
      if (error is MaxAuthException && error.statusCode == 401) {
        await _clearSession();
      }
      rethrow;
    }
  }

  Future<String> requireAccessToken() async {
    if (_tokenNeedsRefresh) {
      try {
        final refreshed = await refresh();
        if (!refreshed && !_hasUsableAccessToken) {
          throw Exception('Your MAX Account session has expired. Sign in again.');
        }
      } catch (error) {
        if (!_hasUsableAccessToken) rethrow;
      }
    }

    final token = _accessToken;
    if (token == null || !_hasUsableAccessToken) {
      throw Exception('Your MAX Account session has expired. Sign in again.');
    }
    return token;
  }

  Future<String> refreshAfterUnauthorized(String rejectedToken) async {
    if (_accessToken != rejectedToken && _hasUsableAccessToken && _accessToken != null) {
      return _accessToken!;
    }
    final refreshed = await refresh();
    if (!refreshed || _accessToken == null) {
      await _clearSession();
      throw Exception('Your MAX Account session has expired. Sign in again.');
    }
    return _accessToken!;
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
      return true;
    } catch (error) {
      if (_isInvalidRefreshGrant(error)) {
        await _clearSession();
        return false;
      }
      rethrow;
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
    var token = _accessToken;
    if (token == null) return;

    Future<http.Response> fetchUserInfo(String accessToken) {
      return _http.get(
        Uri.parse(AppConfig.userInfoEndpoint),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      ).timeout(const Duration(seconds: 20));
    }

    var response = await fetchUserInfo(token);
    if (response.statusCode == 401) {
      token = await refreshAfterUnauthorized(token);
      response = await fetchUserInfo(token);
    }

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
      throw MaxAuthException(
        'MAX Auth could not verify this account.',
        statusCode: response.statusCode,
      );
    }

    final parsed = MaxUser.fromJson(Map<String, dynamic>.from(payload));
    if (parsed.id.isEmpty) {
      throw Exception('MAX Auth returned an account without a user ID.');
    }
    user = parsed;
  }

  Future<void> signOut() async {
    try {
      await _signOutInternal();
    } finally {
      _notifyChanged();
    }
  }

  Future<void> _signOutInternal() async {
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
    await _clearSessionInternal();
    _notifyChanged();
  }

  Future<void> _clearSessionInternal() async {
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
