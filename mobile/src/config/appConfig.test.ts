import {AppConfig, apiUrl} from './appConfig';

describe('MAX AI mobile configuration', () => {
  it('uses the final Android application identity', () => {
    expect(AppConfig.androidApplicationId).toBe('com.maxai.ttfl');
  });

  it('uses the Android-specific MAX Auth redirect URI', () => {
    expect(AppConfig.redirectUrl).toBe('com.maxai.ttfl:/oauthredirect');
  });

  it('does not request scopes that are not granted to the native client', () => {
    expect(AppConfig.scopes).toContain('offline_access');
    expect(AppConfig.scopes).toContain('profile:read');
    expect(AppConfig.scopes).toContain('memory:read');
    expect(AppConfig.scopes).not.toContain('connected-apps:read');
    expect(AppConfig.scopes).not.toContain('profile:write');
    expect(AppConfig.scopes).not.toContain('memory:write');
  });

  it('normalizes API URL separators', () => {
    expect(apiUrl('https://example.test/api/', '/v1/chat')).toBe(
      'https://example.test/api/v1/chat',
    );
  });
});
