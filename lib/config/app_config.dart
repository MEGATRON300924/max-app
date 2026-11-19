/// Central configuration for the native Max AI client.
///
/// The Android OAuth client is a public PKCE client. Never put a client secret
/// in this application or in its build arguments.
abstract final class AppConfig {
  static const appName = 'Max AI';

  static const authBase = 'https://auth.max-ai.name.ng/api/v1';
  static const backendBase = 'https://max-backend-z0ee.onrender.com/api/v1';
  static const webBase = 'https://chat.max-ai.name.ng';

  static const androidApplicationId = 'ng.name.maxai.max_chat';
  static const redirectScheme = 'ng.name.maxai.maxchat';
  static const redirectUri = '$redirectScheme:/oauthredirect';

  static const clientId = String.fromEnvironment(
    'MAX_AI_ANDROID_CLIENT_ID',
    defaultValue: 'max_client_MK-upBUW5g5FTqiI',
  );

  static const scopes = <String>[
    'openid',
    'profile',
    'email',
    'offline_access',
    'profile:read',
    'email:read',
    'account:read',
    'identity:read',
    'memory:read',
    'connected-apps:read',
  ];

  static const authorizationEndpoint = '$authBase/oauth/authorize';
  static const tokenEndpoint = '$authBase/oauth/token';
  static const userInfoEndpoint = '$authBase/oauth/userinfo';
  static const revokeEndpoint = '$authBase/oauth/revoke';

  static String _normalizePath(String path) =>
      path.startsWith('/') ? path.substring(1) : path;

  static Uri backendUri(String path) =>
      Uri.parse('$backendBase/${_normalizePath(path)}');
  static Uri webApiUri(String path) =>
      Uri.parse('$webBase/${_normalizePath(path)}');
  static Uri authApiUri(String path) =>
      Uri.parse('$authBase/${_normalizePath(path)}');
}
