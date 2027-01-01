const authBase = 'https://auth.max-ai.name.ng/api/v1';
const clientId = 'max_client_MK-upBUW5g5FTqiI';
const redirectUri = 'com.maxai.ttfl:/oauthredirect';
const scopes = [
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
];

async function main() {
  const query = new URLSearchParams({
    client_id: clientId,
    redirect_uri: redirectUri,
    scope: scopes.join(' '),
  });
  const response = await fetch(`${authBase}/oauth/client-tester?${query}`, {
    headers: {Accept: 'application/json'},
    signal: AbortSignal.timeout(20_000),
  });
  const envelope = await response.json().catch(() => null);
  const result = envelope?.data ?? envelope;

  if (!response.ok || !result || typeof result !== 'object') {
    throw new Error(`MAX Auth client validation endpoint failed (${response.status}).`);
  }

  const checks = Array.isArray(result.checks) ? result.checks : [];
  const failed = checks.filter(check => check?.key !== 'branding' && check?.ok !== true);
  const valid =
    result.valid === true
    && result.client?.clientId === clientId
    && result.client?.tokenEndpointAuthMethod === 'none'
    && Array.isArray(result.redirectUris)
    && result.redirectUris.includes(redirectUri)
    && failed.length === 0;

  if (!valid) {
    const details = failed.map(check => `${check.label ?? check.key}: ${check.detail ?? 'failed'}`);
    if (!Array.isArray(result.redirectUris) || !result.redirectUris.includes(redirectUri)) {
      details.push(`Register this exact redirect URI in MAX Auth: ${redirectUri}`);
    }
    if (result.client?.tokenEndpointAuthMethod !== 'none') {
      details.push('The Android OAuth client must be public and use Authorization Code + PKCE.');
    }
    throw new Error(details.join('\\n') || 'MAX Auth rejected the Android OAuth client configuration.');
  }

  console.log('MAX Auth Android client, redirect URI and requested scopes are valid.');
}

main().catch(error => {
  console.error(`MAX Auth validation failed: ${error instanceof Error ? error.message : String(error)}`);
  process.exitCode = 1;
});
