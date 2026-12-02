import {authorize, refresh} from 'react-native-app-auth';
import * as Keychain from 'react-native-keychain';
import {AppConfig} from '../config/appConfig';
import type {MaxUser} from '../types/chat';

type StoredSession = {
  accessToken: string;
  refreshToken?: string;
  expiresAt?: number;
};

const KEYCHAIN_SERVICE = 'com.maxai.ttfl.auth-session';
const CLOCK_SKEW_MS = 60_000;

const authConfig = {
  issuer: AppConfig.authBase,
  clientId: AppConfig.clientId,
  redirectUrl: AppConfig.redirectUrl,
  scopes: [...AppConfig.scopes],
  usePKCE: true,
  serviceConfiguration: {
    authorizationEndpoint: `${AppConfig.authBase}/oauth/authorize`,
    tokenEndpoint: `${AppConfig.authBase}/oauth/token`,
    revocationEndpoint: `${AppConfig.authBase}/oauth/revoke`,
  },
  additionalParameters: {prompt: 'select_account' as const},
};

class MaxAuthRequestError extends Error {
  constructor(message: string, readonly statusCode: number) {
    super(message);
    this.name = 'MaxAuthRequestError';
  }
}

function isInvalidRefreshGrant(error: unknown): boolean {
  const value = error && typeof error === 'object' ? error as Record<string, unknown> : {};
  const message = [value.code, value.error, value.message, error instanceof Error ? error.message : '']
    .filter(Boolean)
    .join(' ')
    .toLowerCase();
  return /invalid_grant|invalid refresh token|refresh token.{0,20}(invalid|expired)|refresh_token_invalid/.test(message);
}

type Listener = (user: MaxUser | null) => void;

class MaxAuthService {
  private session: StoredSession | null = null;
  private currentUser: MaxUser | null = null;
  private refreshInFlight: Promise<boolean> | null = null;
  private listeners = new Set<Listener>();

  get user(): MaxUser | null {
    return this.currentUser;
  }

  get isSignedIn(): boolean {
    return Boolean(this.session?.accessToken && this.currentUser);
  }

  subscribe(listener: Listener): () => void {
    this.listeners.add(listener);
    listener(this.currentUser);
    return () => this.listeners.delete(listener);
  }

  private notify(): void {
    this.listeners.forEach(listener => listener(this.currentUser));
  }

  async initialize(): Promise<MaxUser | null> {
    let stored: Awaited<ReturnType<typeof Keychain.getGenericPassword>>;
    try {
      stored = await Keychain.getGenericPassword({service: KEYCHAIN_SERVICE});
    } catch {
      return null;
    }
    if (!stored) return null;

    let parsed: StoredSession;
    try {
      parsed = JSON.parse(stored.password) as StoredSession;
    } catch {
      await this.clearSession();
      return null;
    }
    if (!parsed.accessToken) {
      await this.clearSession();
      return null;
    }
    this.session = parsed;

    if (this.needsRefresh()) {
      try {
        const refreshed = await this.refreshSession();
        if (!refreshed && !this.hasUsableAccessToken()) {
          await this.clearSession();
          return null;
        }
      } catch {
        // A temporary network failure must not erase a still-usable session.
        if (!this.hasUsableAccessToken()) return null;
      }
    }

    try {
      return await this.loadUser();
    } catch (error) {
      if (error instanceof MaxAuthRequestError && error.statusCode === 401) {
        await this.clearSession();
      }
      return null;
    }
  }

  async signIn(): Promise<MaxUser> {
    const result = await authorize(authConfig);
    if (!result.accessToken) {
      throw new Error('MAX Auth did not return an access token.');
    }

    this.session = {
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      expiresAt: result.accessTokenExpirationDate
        ? Date.parse(result.accessTokenExpirationDate)
        : undefined,
    };
    await this.persistSession();
    try {
      return await this.loadUser();
    } catch (error) {
      if (error instanceof MaxAuthRequestError && error.statusCode === 401) {
        await this.clearSession();
      }
      throw error;
    }
  }

  async getAccessToken(): Promise<string> {
    if (this.needsRefresh()) {
      try {
        const refreshed = await this.refreshSession();
        if (!refreshed && !this.hasUsableAccessToken()) {
          throw new Error('Your MAX Account session has expired. Sign in again.');
        }
      } catch (error) {
        if (!this.hasUsableAccessToken()) throw error;
      }
    }

    const token = this.session?.accessToken;
    if (!token || !this.hasUsableAccessToken()) {
      throw new Error('Sign in to your MAX Account to continue.');
    }
    return token;
  }

  async refreshAfterUnauthorized(rejectedToken: string): Promise<string> {
    if (this.session?.accessToken !== rejectedToken) {
      return this.getAccessToken();
    }
    const refreshed = await this.refreshSession();
    if (!refreshed || !this.session?.accessToken) {
      await this.clearSession();
      throw new Error('Your MAX Account session has expired. Sign in again.');
    }
    return this.session.accessToken;
  }

  private needsRefresh(): boolean {
    if (!this.session?.accessToken) return true;
    return typeof this.session.expiresAt === 'number'
      && this.session.expiresAt <= Date.now() + CLOCK_SKEW_MS;
  }

  private hasUsableAccessToken(): boolean {
    if (!this.session?.accessToken) return false;
    return typeof this.session.expiresAt !== 'number'
      || this.session.expiresAt > Date.now();
  }

  private refreshSession(): Promise<boolean> {
    if (this.refreshInFlight) return this.refreshInFlight;
    const operation = this.performRefresh();
    this.refreshInFlight = operation;
    return operation.finally(() => {
      if (this.refreshInFlight === operation) this.refreshInFlight = null;
    });
  }

  private async performRefresh(): Promise<boolean> {
    const refreshToken = this.session?.refreshToken;
    if (!refreshToken) return false;

    try {
      const result = await refresh(authConfig, {refreshToken});
      if (!result.accessToken) return false;

      this.session = {
        accessToken: result.accessToken,
        refreshToken: result.refreshToken || refreshToken,
        expiresAt: result.accessTokenExpirationDate
          ? Date.parse(result.accessTokenExpirationDate)
          : undefined,
      };
      await this.persistSession();
      return true;
    } catch (error) {
      if (isInvalidRefreshGrant(error)) {
        await this.clearSession();
        return false;
      }
      throw error;
    }
  }

  private async persistSession(): Promise<void> {
    if (!this.session) return;
    await Keychain.setGenericPassword(
      'max-auth-session',
      JSON.stringify(this.session),
      {service: KEYCHAIN_SERVICE},
    );
  }

  private async loadUser(): Promise<MaxUser> {
    let token = this.session?.accessToken;
    if (!token) throw new Error('No MAX Auth access token is available.');

    const fetchUserInfo = (accessToken: string) => fetch(`${AppConfig.authBase}/oauth/userinfo`, {
      headers: {
        Accept: 'application/json',
        Authorization: `Bearer ${accessToken}`,
      },
    });
    let response = await fetchUserInfo(token);
    if (response.status === 401) {
      token = await this.refreshAfterUnauthorized(token);
      response = await fetchUserInfo(token);
    }
    const body: unknown = await response.json().catch(() => null);
    if (!response.ok) {
      throw new MaxAuthRequestError('MAX Auth could not verify this account.', response.status);
    }

    const payload = this.unwrapUser(body);
    const id = String(payload.sub ?? payload.id ?? payload.userId ?? payload.user_id ?? '');
    if (!id) throw new Error('MAX Auth returned an account without a user ID.');

    this.currentUser = {
      id,
      name: String(payload.name ?? payload.displayName ?? payload.username ?? 'MAX User'),
      email: String(payload.email ?? ''),
      picture: this.optionalString(payload.picture ?? payload.avatarUrl ?? payload.avatar_url),
      betaTesterApproved:
        payload.betaTesterApproved === true
        || payload.beta_tester_approved === true
        || payload.betaStatus === 'approved',
    };
    this.notify();
    return this.currentUser;
  }

  private unwrapUser(body: unknown): Record<string, unknown> {
    if (!body || typeof body !== 'object') {
      throw new Error('MAX Auth returned an invalid account response.');
    }
    const root = body as Record<string, unknown>;
    const data = root.data && typeof root.data === 'object'
      ? root.data as Record<string, unknown>
      : null;
    const candidate = data?.user ?? root.user ?? data ?? root;
    if (!candidate || typeof candidate !== 'object') {
      throw new Error('MAX Auth returned an invalid account response.');
    }
    return candidate as Record<string, unknown>;
  }

  private optionalString(value: unknown): string | undefined {
    return typeof value === 'string' && value.length > 0 ? value : undefined;
  }

  async signOut(): Promise<void> {
    const refreshToken = this.session?.refreshToken;
    if (refreshToken) {
      try {
        await fetch(`${AppConfig.authBase}/oauth/revoke`, {
          method: 'POST',
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: `token=${encodeURIComponent(refreshToken)}&token_type_hint=refresh_token&client_id=${encodeURIComponent(AppConfig.clientId)}`,
        });
      } catch {
        // Local sign-out must still complete if the revocation service is unavailable.
      }
    }
    await this.clearSession();
  }

  private async clearSession(): Promise<void> {
    this.session = null;
    this.currentUser = null;
    await Keychain.resetGenericPassword({service: KEYCHAIN_SERVICE});
    this.notify();
  }
}

export const maxAuth = new MaxAuthService();
