class AppConfig {
  static const appName = 'Max AI';
  static const authBase = 'https://auth.max-ai.name.ng/api/v1';
  static const backendBase = 'https://max-backend-z0ee.onrender.com/api/v1';
  static const webBase = 'https://chat.max-ai.name.ng';
  static const clientId = String.fromEnvironment('MAX_AI_ANDROID_CLIENT_ID', defaultValue: 'max_client_MK-upBUW5g5FTqiI');
  // Register this exact native callback on the existing public MAX Auth client.
  static const redirectUri = 'ng.name.maxai.maxchat:/oauthredirect';
  static const scopes = <String>['openid','profile','email','offline_access','profile:read','email:read','account:read','identity:read','memory:read'];
  static const authorizationEndpoint = '$authBase/oauth/authorize';
  static const tokenEndpoint = '$authBase/oauth/token';
  static const userInfoEndpoint = '$authBase/oauth/userinfo';
  static const revokeEndpoint = '$authBase/oauth/revoke';
}
