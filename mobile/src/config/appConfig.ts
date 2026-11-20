export const AppConfig = {
  appName: 'Max AI',
  androidApplicationId: 'com.maxai.ttfl',
  authBase: 'https://auth.max-ai.name.ng/api/v1',
  backendBase: 'https://max-backend-z0ee.onrender.com/api/v1',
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
  ],
} as const;

export function apiUrl(base: string, path: string): string {
  const normalized = path.replace(/^\\/+/, '');
  return `${base.replace(/\\/+$/, '')}/${normalized}`;
}
