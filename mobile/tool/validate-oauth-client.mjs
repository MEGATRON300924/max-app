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
];

const MAX_ATTEMPTS = 3;
const REQUEST_TIMEOUT_MS = 20_000;
const MAX_RETRY_DELAY_MS = 10_000;

function retryDelay(response, attempt) {
  const retryAfter = response?.headers?.get('retry-after');
  if (retryAfter) {
    const seconds = Number(retryAfter);
    const retryAt = Number.isFinite(seconds)
      ? Date.now() + seconds * 1000
      : Date.parse(retryAfter);
    if (Number.isFinite(retryAt)) {
      return Math.min(MAX_RETRY_DELAY_MS, Math.max(0, retryAt - Date.now()));
    }
  }
  return Math.min(MAX_RETRY_DELAY_MS, 1_000 * 2 ** (attempt - 1));
}

function isRetryableStatus(status) {
  return status === 429 || status === 500 || status === 502 || status === 503 || status === 504;
}

async function requestClientValidation(url) {
  let lastError;

  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt += 1) {
    let response;
    try {
      response = await fetch(url, {
        headers: {Accept: 'application/json'},
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
    } catch (error) {
      lastError = error;
      if (attempt === MAX_ATTEMPTS) break;
      const delay = Math.min(MAX_RETRY_DELAY_MS, 1_000 * 2 ** (attempt - 1));
      console.warn(`MAX Auth validation request failed on attempt ${attempt}/${MAX_ATTEMPTS}; retrying in ${delay}ms.`);
      await new Promise(resolve => setTimeout(resolve, delay));
      continue;
    }

    if (response.ok) return response;

    if (!isRetryableStatus(response.status) || attempt === MAX_ATTEMPTS) {
      throw new Error(`MAX Auth client validation endpoint failed (${response.status}) after ${attempt} attempt(s).`);
    }

    const delay = retryDelay(response, attempt);
    console.warn(`MAX Auth validation returned HTTP ${response.status} on attempt ${attempt}/${MAX_ATTEMPTS}; retrying in ${delay}ms.`);
    await new Promise(resolve => setTimeout(resolve, delay));
  }

  throw new Error(
    `MAX Auth client validation request failed after ${MAX_ATTEMPTS} attempts: ${lastError instanceof Error ? lastError.message : String(lastError)}`,
  );
}

async function main() {
  const query = new URLSearchParams({
    client_id: clientId,
    redirect_uri: redirectUri,
    scope: scopes.join(' '),
  });
  const response = await requestClientValidation(`${authBase}/oauth/client-tester?${query}`);
  const envelope = await response.json().catch(() => null);
  const result = envelope?.data ?? envelope;

  if (!result || typeof result !== 'object') {
    throw new Error('MAX Auth client validation endpoint returned an invalid JSON response.');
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
