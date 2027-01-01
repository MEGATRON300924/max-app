export const AppConfig = {
  appName: 'Max AI',
  androidApplicationId: 'com.maxai.ttfl',
  authBase: 'https://auth.max-ai.name.ng/api/v1',
  backendBase: 'https://ai.max-ai.name.ng/api/v1',
  webBase: 'https://chat.max-ai.name.ng',
  clientId: 'max_client_MK-upBUW5g5FTqiI',
  redirectUrl: 'com.maxai.ttfl:/oauthredirect',
  scopes: [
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
    'connected-apps:write',
  ],
} as const;

export function apiUrl(base: string, path: string): string {
  const normalizedBase = base.endsWith('/') ? base.slice(0, -1) : base;
  const normalizedPath = path.startsWith('/') ? path.slice(1) : path;
  return `${normalizedBase}/${normalizedPath}`;
}
