import 'dart:convert';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class MaxUser {
  const MaxUser({required this.id, required this.name, required this.email, this.picture,this.betaTesterApproved=false});
  final String id, name, email;
  final String? picture;
  final bool betaTesterApproved;
  factory MaxUser.fromJson(Map<String,dynamic> j) => MaxUser(
    id: (j['sub'] ?? j['id'] ?? '').toString(),
    name: (j['name'] ?? j['displayName'] ?? j['username'] ?? 'MAX User').toString(),
    email: (j['email'] ?? '').toString(),
    picture: (j['picture'] ?? j['avatarUrl'] ?? j['avatar_url'])?.toString(),
    betaTesterApproved: j['betaTesterApproved']==true || j['beta_tester_approved']==true || j['betaStatus']=='approved',
  );
}

class MaxAuthService {
  MaxAuthService._();
  static final instance = MaxAuthService._();
  final _appAuth = const FlutterAppAuth();
  final _storage = const FlutterSecureStorage();
  String? _accessToken, _refreshToken;
  MaxUser? user;
  String? get accessToken => _accessToken;
  bool get isSignedIn => _accessToken != null && user != null;

  Future<void> initialize() async {
    _refreshToken = await _storage.read(key: 'max_refresh_token');
    _accessToken = await _storage.read(key: 'max_access_token');
    if (_refreshToken != null) {
      if (!await refresh() && _accessToken != null) await _loadUser();
    } else if (_accessToken != null) {
      await _loadUser();
    }
  }

  Future<void> signIn() async {
    if(AppConfig.clientId=='MAX_CHAT_ANDROID_CLIENT_ID_REQUIRED'||AppConfig.clientId.isEmpty){throw Exception('Create the MAX Chat Android OAuth client in MAX Auth and set MAX_CHAT_ANDROID_CLIENT_ID in the GitHub repository variables.');}
    final result = await _appAuth.authorizeAndExchangeCode(AuthorizationTokenRequest(
      AppConfig.clientId, AppConfig.redirectUri,
      serviceConfiguration: const AuthorizationServiceConfiguration(
        authorizationEndpoint: AppConfig.authorizationEndpoint,
        tokenEndpoint: AppConfig.tokenEndpoint,
      ),
      scopes: AppConfig.scopes,
      promptValues: const ['select_account'],
    ));
    if (result?.accessToken == null) throw Exception('MAX Auth did not return an access token.');
    await _store(result!.accessToken!, result.refreshToken);
    await _loadUser();
  }

  Future<String> requireAccessToken() async {
    if (_accessToken != null) return _accessToken!;
    if (await refresh()) return _accessToken!;
    throw Exception('Your MAX Account session has expired. Sign in again.');
  }

  Future<bool> refresh() async {
    final refreshToken = _refreshToken ?? await _storage.read(key: 'max_refresh_token');
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final result = await _appAuth.token(TokenRequest(
        AppConfig.clientId, AppConfig.redirectUri, refreshToken: refreshToken,
        serviceConfiguration: const AuthorizationServiceConfiguration(
          authorizationEndpoint: AppConfig.authorizationEndpoint,
          tokenEndpoint: AppConfig.tokenEndpoint,
        ),
        scopes: AppConfig.scopes,
      ));
      if (result?.accessToken == null) return false;
      await _store(result!.accessToken!, result.refreshToken ?? refreshToken);
      await _loadUser();
      return true;
    } catch (_) { return false; }
  }

  Future<void> _store(String access, String? refresh) async {
    _accessToken = access;
    await _storage.write(key: 'max_access_token', value: access);
    if (refresh != null && refresh.isNotEmpty) {
      _refreshToken = refresh;
      await _storage.write(key: 'max_refresh_token', value: refresh);
    }
  }

  Future<void> _loadUser() async {
    final token = _accessToken;
    if (token == null) return;
    final response = await http.get(Uri.parse(AppConfig.userInfoEndpoint), headers: {
      'Accept':'application/json','Authorization':'Bearer $token'
    });
    final raw = response.body.isEmpty ? <String,dynamic>{} : (await _decode(response.body));
    final payload = raw is Map<String,dynamic> ? (raw['data']?['user'] ?? raw['user'] ?? raw['data'] ?? raw) : raw;
    if (response.statusCode < 200 || response.statusCode >= 300 || payload is! Map<String,dynamic> || (payload['sub'] == null && payload['id'] == null && payload['userId'] == null)) {
      throw Exception('MAX Auth could not verify this account. Please sign in again.');
    }
    user = MaxUser.fromJson(payload);
  }

  Future<dynamic> _decode(String body) async {
    try { return jsonDecode(body); } catch (_) { return <String,dynamic>{}; }
  }

  Future<void> signOut() async {
    final refreshToken = _refreshToken;
    if (refreshToken != null) {
      try {
        await http.post(Uri.parse(AppConfig.revokeEndpoint),
          headers: {'Content-Type':'application/x-www-form-urlencoded'},
          body: {'token':refreshToken,'token_type_hint':'refresh_token','client_id':AppConfig.clientId});
      } catch (_) {}
    }
    _accessToken = null; _refreshToken = null; user = null;
    await _storage.delete(key:'max_access_token');
    await _storage.delete(key:'max_refresh_token');
  }
}
