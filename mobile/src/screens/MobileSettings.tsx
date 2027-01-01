import React, {useCallback, useEffect, useMemo, useState} from 'react';
import {
  ActivityIndicator, Alert, Image, Linking, Pressable, ScrollView,
  StyleSheet, Switch, Text, TextInput, View,
} from 'react-native';
import type {MaxUser} from '../types/chat';
import {maxApi, MaxApiError} from '../services/maxApi';
import {loadMobilePreferences, saveMobilePreferences, type MobilePreferences, DEFAULT_MOBILE_PREFERENCES} from '../services/mobilePreferences';

type JsonMap = Record<string, unknown>;
type Props = {
  user: MaxUser;
  canAccessSchools: boolean;
  canAccessMaxCode: boolean;
  tabVisibility: {schools: boolean; maxCode: boolean; animations: boolean};
  onToggleTab: (key: 'schools' | 'maxCode' | 'animations', enabled: boolean) => void;
  notificationsEnabled: boolean;
  notificationsBusy: boolean;
  onToggleNotifications: (enabled: boolean) => void;
  onSignOut: () => void;
  onPreferencesChange: (preferences: MobilePreferences) => void;
  onBack: () => void;
};

const styles = StyleSheet.create({
  screen: {flex: 1, backgroundColor: '#090A0C'},
  content: {padding: 18, paddingBottom: 48},
  heading: {flexDirection: 'row', alignItems: 'center', gap: 16, marginBottom: 22},
  back: {color: '#83B6FF', fontSize: 14},
  title: {color: '#F4F6F8', fontSize: 21, fontWeight: '800'},
  section: {color: '#929AA5', fontSize: 10, fontWeight: '800', letterSpacing: 1.2, marginTop: 24, marginBottom: 9},
  card: {padding: 15, borderRadius: 15, backgroundColor: '#14171D', borderWidth: 1, borderColor: '#2A303A', marginBottom: 9},
  profile: {alignItems: 'center', paddingVertical: 22},
  avatar: {width: 64, height: 64, borderRadius: 32, marginBottom: 12},
  initials: {width: 64, height: 64, borderRadius: 32, backgroundColor: '#293A50', alignItems: 'center', justifyContent: 'center', marginBottom: 12},
  initialsText: {color: '#F4F6F8', fontSize: 20, fontWeight: '800'},
  name: {color: '#F4F6F8', fontSize: 16, fontWeight: '800'},
  muted: {color: '#929AA5', fontSize: 12, marginTop: 5, lineHeight: 18},
  row: {minHeight: 62, flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 11, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: '#2A303A'},
  rowCopy: {flex: 1, gap: 4},
  rowTitle: {color: '#F4F6F8', fontSize: 13, fontWeight: '700'},
  rowHint: {color: '#929AA5', fontSize: 11, lineHeight: 16},
  action: {paddingHorizontal: 12, paddingVertical: 8, borderRadius: 9, backgroundColor: '#22344B'},
  actionText: {color: '#C6DCFA', fontSize: 11, fontWeight: '800'},
  danger: {borderColor: '#693D43', borderWidth: 1, backgroundColor: 'transparent', marginTop: 24, alignItems: 'center'},
  dangerText: {color: '#FF8585', fontSize: 13, fontWeight: '800'},
  search: {minHeight: 42, color: '#F4F6F8', borderWidth: 1, borderColor: '#2A303A', borderRadius: 10, paddingHorizontal: 12, marginBottom: 10, backgroundColor: '#10151C'},
  integrationTitle: {color: '#F4F6F8', fontSize: 14, fontWeight: '800'},
  integrationMeta: {color: '#929AA5', fontSize: 10, marginTop: 3},
  status: {color: '#BBD5FF', fontSize: 9, fontWeight: '800', backgroundColor: '#1B2B40', paddingHorizontal: 8, paddingVertical: 5, borderRadius: 7, overflow: 'hidden'},
  error: {color: '#FF8585', fontSize: 12, lineHeight: 18, marginVertical: 8},
  empty: {color: '#929AA5', fontSize: 12, lineHeight: 18, paddingVertical: 12},
});

function map(value: unknown): JsonMap {
  return value && typeof value === 'object' && !Array.isArray(value) ? value as JsonMap : {};
}
function initials(name: string): string {
  return name.trim().split(/\s+/).slice(0, 2).map(part => part[0] ?? '').join('').toUpperCase() || 'M';
}
function providerKeys(value: unknown): string[] {
  const provider = String(value ?? '').toUpperCase();
  const aliases: Record<string, string[]> = {
    GOOGLE: ['GOOGLE', 'GOOGLE_CALENDAR', 'GOOGLE_DRIVE', 'GMAIL'],
    SPOTIFY: ['SPOTIFY'],
    YOUTUBE_MUSIC: ['YOUTUBE_MUSIC'],
    DISCORD: ['DISCORD'],
    MICROSOFT: ['MICROSOFT', 'MICROSOFT_365'],
    GITHUB: ['GITHUB'],
    X: ['X', 'TWITTER'],
    INSTAGRAM: ['INSTAGRAM'],
    TIKTOK: ['TIKTOK'],
  };
  return aliases[provider] ?? [provider];
}

export function MobileSettings({
  user, canAccessSchools, canAccessMaxCode, tabVisibility, onToggleTab,
  notificationsEnabled, notificationsBusy, onToggleNotifications, onSignOut,
  onPreferencesChange, onBack,
}: Props): React.JSX.Element {
  const [integrations, setIntegrations] = useState<JsonMap[]>([]);
  const [accounts, setAccounts] = useState<JsonMap[]>([]);
  const [subscription, setSubscription] = useState<JsonMap>({});
  const [profile, setProfile] = useState<JsonMap>({});
  const [preferences, setPreferences] = useState<MobilePreferences>(DEFAULT_MOBILE_PREFERENCES);
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busyAccount, setBusyAccount] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [catalogResult, linkedResult, planResult, accountResult] = await Promise.allSettled([
        maxApi.maxAuthIntegrationCatalog(),
        maxApi.connectedAccounts(),
        maxApi.subscriptionMe(),
        maxApi.accountProfile(),
      ]);
      const localPrefs = await loadMobilePreferences(user.id);
      if (catalogResult.status === 'fulfilled') {
        setIntegrations(Array.isArray(catalogResult.value.integrations) ? catalogResult.value.integrations.map(map) : []);
      }
      if (linkedResult.status === 'fulfilled') setAccounts(linkedResult.value);
      if (planResult.status === 'fulfilled') setSubscription(planResult.value);
      if (accountResult.status === 'fulfilled') setProfile(map(accountResult.value.user ?? accountResult.value));
      setPreferences(localPrefs);
      onPreferencesChange(localPrefs);
      if (linkedResult.status === 'rejected' && linkedResult.reason instanceof MaxApiError && linkedResult.reason.statusCode === 403) {
        setError('MAX Auth has not granted this mobile OAuth client connected-app permissions yet. The linked-account list will appear after connected-app access is enabled for this app.');
      } else {
        const hasFailures = [catalogResult, linkedResult, planResult, accountResult]
          .some(result => result.status === 'rejected');
        if (hasFailures) setError('Some account information could not be refreshed. Check your connection and retry.');
      }
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'MAX Account settings could not be loaded.');
    } finally {
      setLoading(false);
    }
  }, [onPreferencesChange, user.id]);

  useEffect(() => { void load(); }, [load]);

  const changePreference = useCallback(async (key: keyof MobilePreferences, value: boolean) => {
    const next = {...preferences, [key]: value};
    setPreferences(next);
    onPreferencesChange(next);
    try {
      await saveMobilePreferences(user.id, next);
    } catch {
      setPreferences(preferences);
      onPreferencesChange(preferences);
      setError('Could not save that preference securely. Please try again.');
    }
  }, [onPreferencesChange, preferences, user.id]);

  const filtered = useMemo(() => integrations.filter(item => {
    const query = search.trim().toLowerCase();
    return !query || [item.name, item.provider, item.category, item.description]
      .some(value => String(value ?? '').toLowerCase().includes(query));
  }), [integrations, search]);

  const unlink = useCallback((account: JsonMap) => {
    const id = String(account.id ?? '');
    const provider = String(account.provider ?? 'service').replace(/_/g, ' ');
    if (!id) {
      setError('MAX Auth did not return a connection identifier. Refresh and try again.');
      return;
    }
    Alert.alert('Disconnect account?', `MAX will remove its saved connection to ${provider}. You can reconnect later.`, [
      {text: 'Cancel', style: 'cancel'},
      {text: 'Disconnect', style: 'destructive', onPress: () => {
        void (async () => {
          setBusyAccount(id);
          setError('');
          try {
            await maxApi.unlinkConnectedAccount(id);
            setAccounts(items => items.filter(item => String(item.id ?? '') !== id));
          } catch (cause) {
            setError(cause instanceof Error ? cause.message : 'Could not disconnect this account.');
          } finally {
            setBusyAccount('');
          }
        })();
      }},
    ]);
  }, []);

  const openAccountCenter = useCallback(async () => {
    try {
      await Linking.openURL('https://myaccount.max-ai.name.ng');
    } catch {
      setError('Could not open MAX Account Center.');
    }
  }, []);

  const openConnectedApps = useCallback(async () => {
    try {
      await Linking.openURL('https://myaccount.max-ai.name.ng/connected-apps');
    } catch {
      setError('Could not open the MAX connected-apps page.');
    }
  }, []);

  const tier = String(subscription.tier ?? map(subscription.plan).tier ?? profile.tier ?? 'FREE').toUpperCase();
  const emailVerified = profile.emailVerified === true || profile.email_verified === true;
  const linkedFor = (provider: unknown) => accounts.filter(account =>
    providerKeys(provider).includes(String(account.provider ?? '').toUpperCase())
      && String(account.status ?? 'CONNECTED').toUpperCase() === 'CONNECTED');

  return (
    <ScrollView style={styles.screen} contentContainerStyle={styles.content}>
      <View style={styles.heading}>
        <Pressable onPress={onBack} accessibilityRole="button" accessibilityLabel="Back to chat">
          <Text style={styles.back}>‹ Back</Text>
        </Pressable>
        <Text style={styles.title}>Settings</Text>
      </View>
      {error ? <Text style={styles.error}>{error}</Text> : null}
      {loading ? <ActivityIndicator color="#83B6FF" /> : null}

      <Text style={styles.section}>MAX ACCOUNT</Text>
      <View style={[styles.card, styles.profile]}>
        {user.picture ? <Image source={{uri: user.picture}} style={styles.avatar} /> :
          <View style={styles.initials}><Text style={styles.initialsText}>{initials(user.name)}</Text></View>}
        <Text style={styles.name}>{String(profile.displayName ?? profile.name ?? user.name)}</Text>
        <Text style={styles.muted}>{String(profile.email ?? user.email)}</Text>
        <Text style={styles.muted}>Email {emailVerified ? 'verified' : 'verification status unavailable'} · {tier} plan</Text>
        <Pressable style={[styles.action, {marginTop: 14}]} onPress={() => void openAccountCenter()}>
          <Text style={styles.actionText}>Manage MAX Account</Text>
        </Pressable>
      </View>
      <View style={styles.card}>
        <Text style={styles.rowTitle}>Subscription</Text>
        <Text style={styles.rowHint}>Your current plan is managed securely by MAX Auth. Plan changes and billing details are handled in MAX Account Center.</Text>
        <Text style={[styles.integrationMeta, {marginTop: 9}]}>Current tier: {tier}</Text>
      </View>

      <Text style={styles.section}>LINKED ACCOUNTS</Text>
      {accounts.map(account => (
        <View key={String(account.id)} style={styles.card}>
          <View style={{flexDirection: 'row', alignItems: 'center', gap: 10}}>
            <View style={styles.rowCopy}>
              <Text style={styles.rowTitle}>{String(account.provider ?? 'Connected service').replace(/_/g, ' ')}</Text>
              <Text style={styles.rowHint}>Status: {String(account.status ?? 'connected').replace(/_/g, ' ').toLowerCase()}</Text>
            </View>
            <Pressable disabled={busyAccount === String(account.id)} onPress={() => unlink(account)} style={styles.action}>
              {busyAccount === String(account.id) ? <ActivityIndicator color="#C6DCFA" size="small" /> : <Text style={styles.actionText}>Disconnect</Text>}
            </Pressable>
          </View>
        </View>
      ))}
      {!loading && accounts.length === 0 ? <Text style={styles.empty}>No external accounts are linked yet.</Text> : null}

      <Text style={styles.section}>CONNECTED APPS</Text>
      <Text style={styles.rowHint}>Connection status is read from MAX Auth. Disconnecting revokes the saved provider connection; available services depend on your plan and granted permissions.</Text>
      <TextInput value={search} onChangeText={setSearch} placeholder="Search connected apps" placeholderTextColor="#778392" style={styles.search} autoCapitalize="none" />
      {filtered.map((item, index) => {
        const id = String(item.id ?? index);
        const name = String(item.name ?? 'Integration');
        const provider = String(item.provider ?? item.id ?? '').toUpperCase();
        const connected = linkedFor(provider).length > 0;
        const actionable = item.actionable === true;
        const status = connected ? 'Connected' : String(item.status ?? 'COMING_SOON').replace(/_/g, ' ').toLowerCase();
        const access = String(item.accessLevel ?? 'NONE');
        return (
          <View key={id} style={styles.card}>
            <View style={{flexDirection: 'row', alignItems: 'center', gap: 8}}>
              <View style={{flex: 1}}>
                <Text style={styles.integrationTitle}>{name}</Text>
                <Text style={styles.integrationMeta}>{provider.replace(/_/g, ' ')} · {access === 'FULL' ? 'Full access' : access === 'BASIC' ? 'Basic access' : 'Plan access required'}</Text>
              </View>
              <Text style={styles.status}>{status}</Text>
            </View>
            {item.description ? <Text style={styles.rowHint}>{String(item.description)}</Text> : null}
            {!connected && actionable ? (
              <View style={{gap: 8}}>
                <Text style={styles.rowHint}>Connection setup is managed securely by MAX Auth.</Text>
                <Pressable onPress={() => void openConnectedApps()} style={[styles.action, {alignSelf: 'flex-start'}]}>
                  <Text style={styles.actionText}>Connect in MAX Account Center</Text>
                </Pressable>
              </View>
            ) : null}
          </View>
        );
      })}
      {!loading && filtered.length === 0 ? <Text style={styles.empty}>No integrations match your search.</Text> : null}
      <Pressable onPress={() => void load()} style={[styles.action, {alignSelf: 'flex-start', marginTop: 4}]}>
        <Text style={styles.actionText}>Refresh connections</Text>
      </Pressable>

      <Text style={styles.section}>MOBILE PREFERENCES</Text>
      <View style={styles.card}>
        <View style={styles.row}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>Animations</Text><Text style={styles.rowHint}>Animated orb and rotating suggestions.</Text></View>
          <Switch value={tabVisibility.animations} onValueChange={value => onToggleTab('animations', value)} />
        </View>
        {canAccessSchools ? <View style={styles.row}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>Schools tab</Text><Text style={styles.rowHint}>Show MAX AI for Schools in navigation.</Text></View>
          <Switch value={tabVisibility.schools} onValueChange={value => onToggleTab('schools', value)} />
        </View> : null}
        {canAccessMaxCode ? <View style={styles.row}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>MAX Code tab</Text><Text style={styles.rowHint}>Show MAX Code in navigation.</Text></View>
          <Switch value={tabVisibility.maxCode} onValueChange={value => onToggleTab('maxCode', value)} />
        </View> : null}
        <View style={styles.row}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>Haptic feedback</Text><Text style={styles.rowHint}>Short vibration for key actions.</Text></View>
          <Switch value={preferences.haptics} onValueChange={value => void changePreference('haptics', value)} />
        </View>
        <View style={styles.row}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>Data saver</Text><Text style={styles.rowHint}>Use lighter image processing to reduce upload size.</Text></View>
          <Switch value={preferences.dataSaver} onValueChange={value => void changePreference('dataSaver', value)} />
        </View>
        <View style={[styles.row, {borderBottomWidth: 0}]}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>Compact composer</Text><Text style={styles.rowHint}>Reduce the chat input area's vertical spacing.</Text></View>
          <Switch value={preferences.compactComposer} onValueChange={value => void changePreference('compactComposer', value)} />
        </View>
      </View>

      <Text style={styles.section}>NOTIFICATIONS</Text>
      <View style={styles.card}>
        <View style={[styles.row, {borderBottomWidth: 0}]}>
          <View style={styles.rowCopy}><Text style={styles.rowTitle}>Background notifications</Text><Text style={styles.rowHint}>Keeps MAX's Android background notification service active.</Text></View>
          <Switch value={notificationsEnabled} disabled={notificationsBusy} onValueChange={onToggleNotifications} />
        </View>
      </View>
      <Pressable style={[styles.card, styles.danger]} onPress={() => Alert.alert('Sign out of MAX?', 'Your local session will be revoked and this device will return to sign-in.', [
        {text: 'Cancel', style: 'cancel'},
        {text: 'Sign out', style: 'destructive', onPress: onSignOut},
      ])}>
        <Text style={styles.dangerText}>Sign out</Text>
      </Pressable>
    </ScrollView>
  );
}
