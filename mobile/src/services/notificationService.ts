import {NativeModules, PermissionsAndroid, Platform} from 'react-native';
import * as Keychain from 'react-native-keychain';
import {maxApi} from './maxApi';
import {maxAuth} from './authService';

const SESSION_SERVICE = 'com.maxai.ttfl.notification-device-session';
const EXTERNAL_ID_SERVICE = 'com.maxai.ttfl.external-device-id';

type StoredDeviceRegistration = {
  userId: string;
  externalDeviceId: string;
  deviceId: string;
  sessionKey: string;
  expiresAt: string;
};

type NativeNotificationBridge = {
  start(deviceId: string, sessionKey: string, expiresAt: string): Promise<boolean>;
  stop(): Promise<boolean>;
  clear(): Promise<boolean>;
  setAppForeground(isForeground: boolean): Promise<boolean>;
};

const bridge = NativeModules.MaxNotificationBridge as NativeNotificationBridge | undefined;

function generateExternalDeviceId(): string {
  const hex = Array.from({length: 32}, () => Math.floor(Math.random() * 16).toString(16)).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-4${hex.slice(13, 16)}-a${hex.slice(17, 20)}-${hex.slice(20, 32)}`;
}

class MaxNotificationService {
  private async readRegistration(): Promise<StoredDeviceRegistration | null> {
    const stored = await Keychain.getGenericPassword({service: SESSION_SERVICE});
    if (!stored) return null;
    try {
      const parsed = JSON.parse(stored.password) as StoredDeviceRegistration;
      if (!parsed.userId || !parsed.deviceId || !parsed.sessionKey || !parsed.expiresAt) return null;
      return parsed;
    } catch {
      await Keychain.resetGenericPassword({service: SESSION_SERVICE});
      return null;
    }
  }

  private async externalDeviceId(): Promise<string> {
    const stored = await Keychain.getGenericPassword({service: EXTERNAL_ID_SERVICE});
    if (stored && stored.password) return stored.password;
    const generated = generateExternalDeviceId();
    await Keychain.setGenericPassword('max-ai-device', generated, {service: EXTERNAL_ID_SERVICE});
    return generated;
  }

  async isEnabledForUser(userId: string): Promise<boolean> {
    if (Platform.OS !== 'android') return false;
    const registration = await this.readRegistration();
    return Boolean(
      registration
      && registration.userId === userId
      && registration.deviceId.length > 0
      && registration.sessionKey.length >= 32,
    );
  }

  async getDeviceId(userId: string): Promise<string | undefined> {
    const registration = await this.readRegistration();
    if (!registration || registration.userId !== userId) return undefined;
    const expiry = Date.parse(registration.expiresAt);
    if (!Number.isFinite(expiry) || expiry <= Date.now()) return undefined;
    return registration.deviceId;
  }

  async enable(userId: string): Promise<void> {
    if (Platform.OS !== 'android') {
      throw new Error('Background notification delivery is currently supported on Android only.');
    }
    if (!bridge) throw new Error('The native MAX notification service is not available in this build.');

    if (Number(Platform.Version) >= 33) {
      const permission = await PermissionsAndroid.request(
        PermissionsAndroid.PERMISSIONS.POST_NOTIFICATIONS,
      );
      if (permission !== PermissionsAndroid.RESULTS.GRANTED) {
        throw new Error('Allow notifications in Android settings to enable MAX background notifications.');
      }
    }

    let registration = await this.readRegistration();
    let sessionValidated = false;

    if (
      registration
      && registration.userId === userId
      && Date.parse(registration.expiresAt) > Date.now() + 60_000
    ) {
      try {
        await maxApi.heartbeatDevice(registration.deviceId, registration.sessionKey);
        sessionValidated = true;
      } catch {
        sessionValidated = false;
      }
    }

    if (!sessionValidated) {
      const externalId = registration?.externalDeviceId || await this.externalDeviceId();
      const created = await maxApi.registerDevice(externalId);
      registration = {
        userId,
        externalDeviceId: externalId,
        deviceId: created.deviceId,
        sessionKey: created.sessionKey,
        expiresAt: created.expiresAt,
      };
      await Keychain.setGenericPassword(
        'max-ai-notification-session',
        JSON.stringify(registration),
        {service: SESSION_SERVICE},
      );
    }

    if (!registration) throw new Error('MAX device registration could not be created.');

    try {
      await bridge.start(registration.deviceId, registration.sessionKey, registration.expiresAt);
    } catch (error) {
      try {
        await maxApi.revokeDevice(registration.deviceId);
      } catch {
        // The device credential expires automatically if the backend cannot be reached.
      }
      await Keychain.resetGenericPassword({service: SESSION_SERVICE});
      throw error;
    }
  }

  async disable(): Promise<void> {
    const registration = await this.readRegistration();
    if (bridge) {
      try {
        await bridge.stop();
      } catch {
        // Continue clearing local credentials even if Android cannot stop the service.
      }
    }

    if (registration?.deviceId && maxAuth.isSignedIn) {
      try {
        await maxApi.revokeDevice(registration.deviceId);
      } catch {
        // Backend device sessions expire after 30 days if revocation cannot be reached.
      }
    }

    await Keychain.resetGenericPassword({service: SESSION_SERVICE});
    if (bridge) {
      try {
        await bridge.clear();
      } catch {
        // Local Keychain state is already cleared.
      }
    }
  }

  async setAppForeground(isForeground: boolean): Promise<void> {
    if (bridge) {
      try {
        await bridge.setAppForeground(isForeground);
      } catch {
        // The notification service may not have been started yet.
      }
    }
  }
}

export const maxNotificationService = new MaxNotificationService();
