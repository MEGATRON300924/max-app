import * as Keychain from 'react-native-keychain';

export type MobilePreferences = {
  animations: boolean;
  haptics: boolean;
  dataSaver: boolean;
  compactComposer: boolean;
};

export const DEFAULT_MOBILE_PREFERENCES: MobilePreferences = {
  animations: true,
  haptics: true,
  dataSaver: false,
  compactComposer: false,
};

function normalize(value: unknown): MobilePreferences {
  const stored = value && typeof value === 'object'
    ? value as Record<string, unknown>
    : {};
  return {
    animations: stored.animations !== false,
    haptics: stored.haptics !== false,
    dataSaver: stored.dataSaver === true,
    compactComposer: stored.compactComposer === true,
  };
}

function serviceName(userId: string): string {
  return `com.maxai.ttfl.mobile-preferences.${userId}`;
}

export async function loadMobilePreferences(userId: string): Promise<MobilePreferences> {
  try {
    const stored = await Keychain.getGenericPassword({service: serviceName(userId)});
    if (!stored) return DEFAULT_MOBILE_PREFERENCES;
    return normalize(JSON.parse(stored.password));
  } catch {
    return DEFAULT_MOBILE_PREFERENCES;
  }
}

export async function saveMobilePreferences(
  userId: string,
  preferences: MobilePreferences,
): Promise<void> {
  await Keychain.setGenericPassword('mobile-preferences', JSON.stringify(preferences), {
    service: serviceName(userId),
  });
}
