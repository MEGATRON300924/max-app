import React, {useCallback, useEffect, useRef, useState} from 'react';
import {
  ActivityIndicator,
  AppState,
  FlatList,
  Image,
  Linking,
  KeyboardAvoidingView,
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StatusBar,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  View,
} from 'react-native';
import Video from 'react-native-video';
import Clipboard from '@react-native-clipboard/clipboard';
import {SafeAreaProvider, SafeAreaView} from 'react-native-safe-area-context';
import {maxAuth} from './src/services/authService';
import {AppConfig} from './src/config/appConfig';
import {maxApi, MaxApiError} from './src/services/maxApi';
import {maxNotificationService} from './src/services/notificationService';
import type {ChatAttachment, ChatFileAttachment, ChatMessage, Conversation, MaxActivity, MaxUser} from './src/types/chat';
import {pickChatImages, uploadChatImage, type PickedImage} from './src/services/attachmentService';
import {openCloudDocument, pickChatDocuments, uploadCloudDocument, type CloudDocument, type PickedDocument} from './src/services/documentService';

const COLORS = {
  background: '#090A0C',
  surface: '#111317',
  surfaceRaised: '#191D23',
  border: '#282D35',
  text: '#F4F6F8',
  muted: '#929AA5',
  accent: '#6AA9FF',
  userBubble: '#1A2637',
  danger: '#FF6B6B',
};

const PROMPTS = [
  {label: 'surf the web', prompt: 'Search the web and help me find useful, up-to-date information about '},
  {label: 'manage your smart home', prompt: 'Help me manage my smart home. '},
  {label: 'code', prompt: 'Help me write, understand, or debug code. '},
  {label: 'learn something new', prompt: 'Teach me something new in a clear, step-by-step way. '},
  {label: 'bring your ideas to life', prompt: 'Help me turn an idea into a practical plan. '},
  {label: 'Play a song', prompt: 'Play a song '},
];

function makeId(): string {
  return `${Date.now()}-${Math.random().toString(36).slice(2, 9)}`;
}

function asAttachmentMap(value: unknown): Record<string, unknown> {
  return value && typeof value === 'object' ? value as Record<string, unknown> : {};
}

function initials(name: string): string {
  return name.trim().split(/\s+/).slice(0, 2).map(part => part[0] ?? '').join('').toUpperCase() || 'M';
}

function activityText(activity: MaxActivity | null): string {
  if (!activity) return 'MAX is responding';
  if (activity.kind === 'thinking') return activity.label || 'Thinking';
  if (activity.kind === 'working') {
    if (activity.filename) return `Working · ${activity.filename}`;
    return activity.label || 'Working';
  }
  if (activity.kind === 'connecting_to_max_home') {
    return activity.label || 'Connecting to MAX Home';
  }
  return activity.label || 'MAX encountered an issue';
}

function AppRoot(): React.JSX.Element {
  const [user, setUser] = useState<MaxUser | null>(maxAuth.user);
  const [authLoading, setAuthLoading] = useState(true);
  const [authError, setAuthError] = useState('');
  const [orbAvailable, setOrbAvailable] = useState(true);
  const [appIsActive, setAppIsActive] = useState(AppState.currentState !== 'background' && AppState.currentState !== 'inactive');
  const [screen, setScreen] = useState<'chat' | 'settings'>('chat');
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [conversations, setConversations] = useState<Conversation[]>([]);
  const [conversationId, setConversationId] = useState<string | null>(null);
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [draft, setDraft] = useState('');
  const [pickedImages, setPickedImages] = useState<PickedImage[]>([]);
  const [pickedDocuments, setPickedDocuments] = useState<PickedDocument[]>([]);
  const [uploadingImages, setUploadingImages] = useState(false);
  const [uploadingDocuments, setUploadingDocuments] = useState(false);
  const [previewImage, setPreviewImage] = useState<ChatAttachment | null>(null);
  const [sending, setSending] = useState(false);
  const [loadingHistory, setLoadingHistory] = useState(false);
  const [activity, setActivity] = useState<MaxActivity | null>(null);
  const [notificationsEnabled, setNotificationsEnabled] = useState(false);
  const [notificationsBusy, setNotificationsBusy] = useState(false);
  const [promptIndex, setPromptIndex] = useState(0);
  const [toast, setToast] = useState('');
  const listRef = useRef<FlatList<ChatMessage>>(null);

  useEffect(() => {
    const unsubscribe = maxAuth.subscribe(setUser);
    maxAuth.initialize()
      .catch(() => setAuthError('MAX Account could not be restored. Please sign in again.'))
      .finally(() => setAuthLoading(false));
    return unsubscribe;
  }, []);

  useEffect(() => {
    if (!user) {
      setConversations([]);
      setConversationId(null);
      setMessages([]);
      return;
    }
    maxApi.conversations()
      .then(setConversations)
      .catch(error => setToast(error instanceof Error ? error.message : 'Could not load chat history.'));
  }, [user]);

  useEffect(() => {
    let active = true;
    if (!user) {
      setNotificationsEnabled(false);
      return () => { active = false; };
    }
    maxNotificationService.isEnabledForUser(user.id)
      .then(async enabled => {
        if (!active) return;
        setNotificationsEnabled(enabled);
        if (enabled) {
          try {
            await maxNotificationService.enable(user.id);
          } catch (error) {
            if (active) {
              setToast(error instanceof Error
                ? error.message
                : 'MAX background notifications could not reconnect.');
            }
          }
        }
      })
      .catch(() => { if (active) setNotificationsEnabled(false); });
    return () => { active = false; };
  }, [user]);

  useEffect(() => {
    void maxNotificationService.setAppForeground(AppState.currentState === 'active');
    const subscription = AppState.addEventListener('change', state => {
      setAppIsActive(state === 'active');
      void maxNotificationService.setAppForeground(state === 'active');
    });
    return () => subscription.remove();
  }, []);

  useEffect(() => {
    const interval = setInterval(() => {
      setPromptIndex(index => (index + 1) % PROMPTS.length);
    }, 4200);
    return () => clearInterval(interval);
  }, []);

  useEffect(() => {
    if (messages.length > 0) {
      requestAnimationFrame(() => listRef.current?.scrollToEnd({animated: true}));
    }
  }, [messages]);


  const showToast = useCallback((message: string) => {
    setToast(message);
    setTimeout(() => setToast(''), 3500);
  }, []);

  const refreshConversations = useCallback(async () => {
    try {
      setConversations(await maxApi.conversations());
    } catch (error) {
      showToast(error instanceof Error ? error.message : 'Could not refresh conversations.');
    }
  }, [showToast]);

  const startNewChat = useCallback(() => {
    setPickedImages([]);
    setPickedDocuments([]);
    setConversationId(null);
    setMessages([]);
    setActivity(null);
    setDrawerOpen(false);
    setScreen('chat');
  }, []);

  const openConversation = useCallback(async (conversation: Conversation) => {
    setDrawerOpen(false);
    setScreen('chat');
    setConversationId(conversation.id);
    setLoadingHistory(true);
    setMessages([]);
    try {
      const result = await maxApi.conversation(conversation.id);
      const root = result.data && typeof result.data === 'object'
        ? result.data as Record<string, unknown>
        : result;
      const rawMessages = Array.isArray(root.messages) ? root.messages
        : Array.isArray(root.items) ? root.items : [];
      const normalized = rawMessages.map((raw): ChatMessage | null => {
        if (!raw || typeof raw !== 'object') return null;
        const item = raw as Record<string, unknown>;
        const role = String(item.role ?? item.sender ?? '').toLowerCase();
        if (role !== 'user' && role !== 'assistant') return null;
        return {
          id: String(item.id ?? makeId()),
          role,
          content: String(item.content ?? item.text ?? ''),
          createdAt: typeof item.createdAt === 'string' ? item.createdAt : undefined,
          attachments: Array.isArray(item.attachments) ? item.attachments.map((rawAttachment): ChatAttachment => {
            const attachment = asAttachmentMap(rawAttachment);
            return {
              id: String(attachment.id ?? makeId()),
              name: String(attachment.name ?? attachment.originalName ?? 'Image'),
              type: String(attachment.type ?? attachment.mimeType ?? 'image/jpeg'),
              sizeBytes: Number(attachment.sizeBytes ?? 0),
              url: String(attachment.url ?? attachment.secureUrl ?? ''),
              width: typeof attachment.width === 'number' ? attachment.width : undefined,
              height: typeof attachment.height === 'number' ? attachment.height : undefined,
            };
          }).filter(item => Boolean(item.url)) : [],
          files: Array.isArray(asAttachmentMap(item.metadata).cloudFiles)
            ? (asAttachmentMap(item.metadata).cloudFiles as unknown[]).map((rawFile): ChatFileAttachment => {
                const file = asAttachmentMap(rawFile);
                return {
                  id: String(file.id ?? ''),
                  name: String(file.name ?? 'Document'),
                  type: String(file.mimeType ?? file.type ?? 'application/octet-stream'),
                  sizeBytes: Number(file.sizeBytes ?? 0),
                };
              }).filter(file => Boolean(file.id))
            : [],
        };
      }).filter((item): item is ChatMessage => item !== null);
      setMessages(normalized);
    } catch (error) {
      showToast(error instanceof Error ? error.message : 'Could not open this conversation.');
    } finally {
      setLoadingHistory(false);
    }
  }, [showToast]);

  const sendMessage = useCallback(async (value?: string) => {
    const content = (value ?? draft).trim() || (pickedImages.length ? 'Please analyse the attached image.' : pickedDocuments.length ? 'Please review the attached document(s).' : '');
    if (!content || sending) return;
    if (!user) { showToast('Sign in to your MAX Account to send messages and sync your chats.'); return; }

    setDraft('');
    setSending(true);
    setUploadingImages(pickedImages.length > 0);
    setUploadingDocuments(pickedDocuments.length > 0);
    setActivity(null);

    let activeConversationId = conversationId;
    try {
      if (!activeConversationId) {
        const created = await maxApi.createConversation();
        activeConversationId = created.id;
        setConversationId(created.id);
        setConversations(items => [created, ...items.filter(item => item.id !== created.id)]);
      }

      const uploadedAttachments: ChatAttachment[] = [];
      const imageContext: string[] = [];
      const uploadedFiles: CloudDocument[] = [];
      const documentContext: string[] = [];
      for (const image of pickedImages) {
        uploadedAttachments.push(await uploadChatImage(activeConversationId, image));
        imageContext.push(await maxApi.analyzeImage(image.base64, image.type, content));
      }
      for (const document of pickedDocuments) {
        const saved = await uploadCloudDocument(document);
        uploadedFiles.push(saved);
        if (document.textContent) {
          documentContext.push('Document: ' + saved.name + '\n' + document.textContent);
        } else if (saved.type === 'application/pdf') {
          documentContext.push('PDF analysis for ' + saved.name + ':\n' + await maxApi.analyzeCloudDocument(saved.id, content || 'Summarize this PDF and identify its important details.'));
        }
      }
      setPickedImages([]);
      setPickedDocuments([]);
      setUploadingImages(false);
      setUploadingDocuments(false);

      const userMessage: ChatMessage = {
        id: makeId(),
        role: 'user',
        content,
        createdAt: new Date().toISOString(),
        attachments: uploadedAttachments,
        files: uploadedFiles.map(file => ({id: file.id, name: file.name, type: file.type, sizeBytes: file.sizeBytes})),
      };
      const assistantId = makeId();
      setMessages(items => [
        ...items,
        userMessage,
        {id: assistantId, role: 'assistant', content: ''},
      ]);

      const deviceId = await maxNotificationService.getDeviceId(user.id).catch(() => undefined);
      await maxApi.sendMessage(activeConversationId, content, {
        onText: delta => {
          setActivity(null);
          setMessages(items => items.map(item =>
            item.id === assistantId ? {...item, content: item.content + delta} : item,
          ));
        },
        onActivity: nextActivity => setActivity(nextActivity),
        onCompleted: () => setActivity(null),
      }, deviceId, uploadedAttachments.map(item => item.id), imageContext.map((value, index) => `Image ${index + 1}: ${value.slice(0, 3800)}`).join('\n\n'), documentContext.join('\n\n').slice(0, 12000), uploadedFiles.map(file => ({id: file.id, name: file.name, mimeType: file.type, sizeBytes: file.sizeBytes})));

      await refreshConversations();
    } catch (error) {
      const message = error instanceof MaxApiError
        ? error.message
        : error instanceof Error ? error.message : 'MAX could not send that message.';
      setMessages(items => {
        const last = items[items.length - 1];
        if (last?.role === 'assistant' && !last.content) {
          return [...items.slice(0, -1), {...last, content: message}];
        }
        return [...items, {id: makeId(), role: 'assistant', content: message}];
      });
    } finally {
      setSending(false);
      setUploadingImages(false);
      setUploadingDocuments(false);
      setActivity(null);
    }
  }, [conversationId, draft, pickedImages, pickedDocuments, refreshConversations, sending, showToast, user]);

  const addImages = useCallback(async () => {
    if (sending || uploadingImages) return;
    try {
      const remaining = Math.max(0, 3 - pickedImages.length);
      if (!remaining) {
        showToast('Attach up to 3 images per message.');
        return;
      }
      const selected = await pickChatImages();
      const accepted = selected.slice(0, remaining);
      setPickedImages(items => [...items, ...accepted]);
      if (selected.length > remaining) showToast('MAX can analyse up to 3 images in one message.');
    } catch (error) {
      showToast(error instanceof Error ? error.message : 'Could not select images.');
    }
  }, [pickedImages.length, sending, showToast, uploadingImages]);

  const removePickedImage = useCallback((uri: string) => {
    setPickedImages(items => items.filter(item => item.uri !== uri));
  }, []);


  const addDocuments = useCallback(async () => {
    if (sending || uploadingDocuments) return;
    try {
      const remaining = Math.max(0, 5 - pickedDocuments.length);
      if (!remaining) {
        showToast('Attach up to 5 documents per message.');
        return;
      }
      const selected = await pickChatDocuments();
      const accepted = selected.slice(0, remaining);
      setPickedDocuments(items => [...items, ...accepted]);
      if (selected.length > remaining) showToast('MAX can attach up to 5 documents in one message.');
    } catch (error) {
      showToast(error instanceof Error ? error.message : 'Could not select documents.');
    }
  }, [pickedDocuments.length, sending, showToast, uploadingDocuments]);

  const removePickedDocument = useCallback((uri: string) => {
    setPickedDocuments(items => items.filter(item => item.uri !== uri));
  }, []);

  const openDocument = useCallback(async (file: ChatFileAttachment) => {
    try {
      await openCloudDocument({id: file.id, name: file.name, type: file.type, sizeBytes: file.sizeBytes});
    } catch (error) {
      showToast(error instanceof Error ? error.message : 'MAX could not open this document.');
    }
  }, [showToast]);

  const signIn = useCallback(async () => {
    setAuthError('');
    setAuthLoading(true);
    try {
      await maxAuth.signIn();
    } catch (error) {
      const message = error instanceof Error ? error.message : 'MAX sign-in was not completed.';
      setAuthError(message);
      showToast(message);
    } finally {
      setAuthLoading(false);
    }
  }, [showToast]);

  const signUp = useCallback(async () => {
    try {
      await Linking.openURL(`${AppConfig.authFrontendBase}/create-account`);
    } catch {
      showToast('MAX Account registration could not be opened. Please try again.');
    }
  }, [showToast]);

  const signOut = useCallback(async () => {
    await maxNotificationService.disable();
    await maxAuth.signOut();
    setScreen('chat');
    setDrawerOpen(false);
  }, []);

  const toggleNotifications = useCallback(async (enabled: boolean) => {
    if (!user || notificationsBusy) return;
    setNotificationsBusy(true);
    try {
      if (enabled) {
        await maxNotificationService.enable(user.id);
        setNotificationsEnabled(true);
        showToast('MAX background notifications are enabled.');
      } else {
        await maxNotificationService.disable();
        setNotificationsEnabled(false);
        showToast('MAX background notifications are disabled.');
      }
    } catch (error) {
      showToast(error instanceof Error ? error.message : 'Could not update notification settings.');
    } finally {
      setNotificationsBusy(false);
    }
  }, [notificationsBusy, showToast, user]);

  const openSettings = useCallback(() => {
    setDrawerOpen(false);
    setScreen('settings');
  }, []);

  return (
    <SafeAreaProvider>
      <SafeAreaView style={styles.app} edges={['top', 'left', 'right', 'bottom']}>
        <StatusBar barStyle="light-content" />
        {screen === 'chat' ? <View style={styles.header}>
          <Pressable accessibilityLabel="Open conversation menu" onPress={() => setDrawerOpen(true)} style={styles.headerIcon}>
            <Text style={styles.headerIconText}>☰</Text>
          </Pressable>
          <View style={styles.headerBrand}>
            <Image source={require('./assets/max-ai-icon.png')} style={styles.headerLogo} resizeMode="contain" />
            <Text style={styles.headerBrandText}>MAX AI</Text>
          </View>
          <Pressable accessibilityLabel="Start a new chat" onPress={startNewChat} style={styles.headerIcon}>
            <Text style={styles.headerIconText}>＋</Text>
          </Pressable>
        </View> : null}

        {screen === 'settings' ? (
          user ? (
            <SettingsScreen
              user={user}
              notificationsEnabled={notificationsEnabled}
              notificationsBusy={notificationsBusy}
              onToggleNotifications={toggleNotifications}
              onBack={() => setScreen('chat')}
              onSignOut={signOut}
            />
          ) : (
            <GuestSettingsScreen
              onBack={() => setScreen('chat')}
              onSignIn={signIn}
              onSignUp={signUp}
            />
          )
        ) : (
          <KeyboardAvoidingView
            style={styles.chatArea}
            behavior={Platform.OS === 'ios' ? 'padding' : 'height'}
            keyboardVerticalOffset={Platform.OS === 'ios' ? 8 : 0}>
            {messages.length === 0 ? (
              <View style={styles.emptyState}>
                {orbAvailable ? (
                  <View style={styles.orbWrap}>
                    <Video
                      source={require('./assets/max-orb.webm')}
                      style={styles.orbVideo}
                      resizeMode="contain"
                      repeat
                      muted
                      paused={!appIsActive}
                      onError={() => setOrbAvailable(false)}
                    />
                  </View>
                ) : null}
                <Text style={styles.greeting}>{user ? `Hello, ${user.name.split(' ')[0]}` : 'The MAX AI Ecosystem'}</Text>
                <Text style={styles.emptyTitle}>{user ? 'What can I help you with?' : 'MAX AI is here to help you'}</Text>
                <Pressable style={styles.rotatingPrompt} onPress={() => sendMessage(PROMPTS[promptIndex].prompt)}>
                  <Text style={styles.promptText}>{PROMPTS[promptIndex].label}</Text>
                  <Text style={styles.promptArrow}>↗</Text>
                </Pressable>
              </View>
            ) : (
              <FlatList
                ref={listRef}
                data={messages}
                keyExtractor={item => item.id}
                contentContainerStyle={styles.messageList}
                keyboardShouldPersistTaps="handled"
                renderItem={({item}) => <MessageBubble message={item} onPreview={setPreviewImage} onOpenFile={openDocument} onCopy={() => { Clipboard.setString(item.content); showToast('Message copied.'); }} />}
                ListHeaderComponent={loadingHistory ? <ActivityIndicator color={COLORS.accent} /> : undefined}
                ListFooterComponent={
                  sending ? (
                    <View style={styles.activityRow}>
                      {activity?.kind === 'connecting_to_max_home' ? (
                        <Image source={require('./assets/max_home.png')} style={styles.activityLogo} />
                      ) : (
                        <ActivityIndicator size="small" color={COLORS.accent} />
                      )}
                      <View style={styles.activityCopy}>
                        <Text style={styles.activityText}>{activityText(activity)}</Text>
                        {activity?.kind === 'working' && typeof activity.progress === 'number' ? (
                          <View style={styles.activityProgressTrack}>
                            <View style={[styles.activityProgressFill, {width: `${activity.progress}%`}]} />
                          </View>
                        ) : null}
                      </View>
                    </View>
                  ) : undefined
                }
              />
            )}

            <View style={styles.composerWrap}>
              {pickedImages.length > 0 ? (
                <View style={styles.attachmentStrip}>
                  {pickedImages.map(image => (
                    <View key={image.uri} style={styles.pickedImageWrap}>
                      <Image source={{uri: image.uri}} style={styles.pickedImage} />
                      <Pressable style={styles.removePickedImage} onPress={() => removePickedImage(image.uri)}>
                        <Text style={styles.removePickedImageText}>×</Text>
                      </Pressable>
                    </View>
                  ))}
                  {uploadingImages ? <Text style={styles.uploadingText}>Uploading images…</Text> : null}
                </View>
              ) : null}
              {pickedDocuments.length > 0 ? (
                <View style={styles.documentStrip}>
                  {pickedDocuments.map(file => (
                    <View key={file.uri} style={styles.pickedDocument}>
                      <Text numberOfLines={1} style={styles.pickedDocumentName}>▤  {file.name}</Text>
                      <Pressable onPress={() => removePickedDocument(file.uri)} style={styles.removeDocument}>
                        <Text style={styles.removePickedImageText}>×</Text>
                      </Pressable>
                    </View>
                  ))}
                  {uploadingDocuments ? <Text style={styles.uploadingText}>Saving to MAX Cloud…</Text> : null}
                </View>
              ) : null}
              <View style={styles.composer}>
                <Pressable accessibilityLabel="Attach images" disabled={sending} onPress={addImages} style={styles.attachButton}>
                  <Text style={styles.attachButtonText}>＋</Text>
                </Pressable>
                <Pressable accessibilityLabel="Attach documents" disabled={sending} onPress={addDocuments} style={styles.attachButton}>
                  <Text style={styles.documentButtonText}>▤</Text>
                </Pressable>
                <TextInput
                  value={draft}
                  onChangeText={setDraft}
                  placeholder="Message MAX…"
                  placeholderTextColor={COLORS.muted}
                  multiline
                  maxLength={10000}
                  editable={!sending}
                  style={styles.input}
                  returnKeyType="default"
                  textAlignVertical="center"
                />
                <Pressable
                  accessibilityLabel="Send message"
                  disabled={(!draft.trim() && pickedImages.length === 0 && pickedDocuments.length === 0) || sending}
                  onPress={() => sendMessage()}
                  style={[styles.sendButton, ((!draft.trim() && pickedImages.length === 0 && pickedDocuments.length === 0) || sending) && styles.sendButtonDisabled]}>
                  {sending ? <ActivityIndicator size="small" color="#08111D" /> : <Text style={styles.sendButtonText}>↑</Text>}
                </Pressable>
              </View>
              <Text style={styles.disclaimer}>MAX can make mistakes. Check important information.</Text>
              {!user ? <>
                {authError ? <Text style={styles.disclaimer}>{authError}</Text> : null}
                <View style={styles.guestActions}>
                  <Pressable disabled={authLoading} style={[styles.guestButton, styles.guestButtonPrimary, authLoading && {opacity: 0.55}]} onPress={signIn}><Text style={styles.guestButtonPrimaryText}>Log in</Text></Pressable>
                  <Pressable disabled={authLoading} style={[styles.guestButton, authLoading && {opacity: 0.55}]} onPress={signUp}><Text style={styles.guestButtonText}>Sign up</Text></Pressable>
                </View>
              </> : null}
            </View>
          </KeyboardAvoidingView>
        )}

        {previewImage ? (
          <Modal visible animationType="fade" transparent onRequestClose={() => setPreviewImage(null)}>
            <View style={styles.imagePreviewBackdrop}>
              <Pressable style={styles.imagePreviewClose} onPress={() => setPreviewImage(null)}>
                <Text style={styles.closeText}>×</Text>
              </Pressable>
              <Image source={{uri: previewImage.url}} style={styles.imagePreviewFull} resizeMode="contain" />
              <Text style={styles.imagePreviewName}>{previewImage.name}</Text>
            </View>
          </Modal>
        ) : null}
        {toast ? <View style={styles.toast}><Text style={styles.toastText}>{toast}</Text></View> : null}

        <Modal visible={drawerOpen} animationType="fade" transparent onRequestClose={() => setDrawerOpen(false)}>
          <View style={styles.modalBackdrop}>
            <View style={styles.drawer}>
              <View style={styles.drawerHeader}>
                <View style={styles.drawerBrand}><Image source={require("./assets/max-ai-icon.png")} style={styles.drawerLogo} resizeMode="contain" /><Text style={styles.drawerTitle}>MAX AI</Text></View>
                <Pressable onPress={() => setDrawerOpen(false)}><Text style={styles.closeText}>×</Text></Pressable>
              </View>
              <Pressable style={styles.newChatButton} onPress={startNewChat}>
                <Text style={styles.newChatText}>＋  New chat</Text>
              </Pressable>
              <Text style={styles.sectionLabel}>RECENT</Text>
              <FlatList
                data={conversations}
                keyExtractor={item => item.id}
                keyboardShouldPersistTaps="handled"
                ListEmptyComponent={<Text style={styles.emptyHistory}>Your conversations will appear here.</Text>}
                renderItem={({item}) => (
                  <Pressable
                    style={[styles.conversationItem, item.id === conversationId && styles.conversationSelected]}
                    onPress={() => openConversation(item)}>
                    <Text numberOfLines={1} style={styles.conversationText}>{item.title}</Text>
                  </Pressable>
                )}
              />
              <View style={styles.drawerFooter}>
                {user ? (
                  <Pressable style={styles.accountRow} onPress={openSettings}>
                    {user.picture ? (
                      <Image source={{uri: user.picture}} style={styles.avatar} />
                    ) : (
                      <View style={styles.avatarFallback}><Text style={styles.avatarInitials}>{initials(user.name)}</Text></View>
                    )}
                    <View style={styles.accountCopy}>
                      <Text numberOfLines={1} style={styles.accountName}>{user.name}</Text>
                      <Text numberOfLines={1} style={styles.accountEmail}>{user.email}</Text>
                    </View>
                    <Text style={styles.chevron}>›</Text>
                  </Pressable>
                ) : (
                  <Pressable style={styles.accountRow} onPress={openSettings}>
                    <Image source={require("./assets/max-ai-icon.png")} style={styles.avatar} resizeMode="contain" />
                    <View style={styles.accountCopy}>
                      <Text style={styles.accountName}>Guest mode</Text>
                      <Text style={styles.accountEmail}>Sign in to sync your chats</Text>
                    </View>
                    <Text style={styles.chevron}>›</Text>
                  </Pressable>
                )}
                <Pressable style={styles.settingsButton} onPress={openSettings}>
                  <Text style={styles.settingsButtonText}>Settings</Text>
                </Pressable>
              </View>
            </View>
            <Pressable style={styles.modalDismiss} onPress={() => setDrawerOpen(false)} />
          </View>
        </Modal>
      </SafeAreaView>
    </SafeAreaProvider>
  );
}

function MessageBubble({message, onPreview, onOpenFile, onCopy}: {message: ChatMessage; onPreview: (attachment: ChatAttachment) => void; onOpenFile: (file: ChatFileAttachment) => void; onCopy: () => void}): React.JSX.Element {
  const isUser = message.role === 'user';
  const [expandedCode, setExpandedCode] = useState<number[]>([]);
  const parts: Array<{type: 'text' | 'code'; value: string; language?: string}> = [];
  const codePattern = /```([a-zA-Z0-9_+.-]*)\n([\s\S]*?)```/g;
  let last = 0;
  let match: RegExpExecArray | null;
  while ((match = codePattern.exec(message.content)) !== null) {
    if (match.index > last) parts.push({type: 'text', value: message.content.slice(last, match.index)});
    parts.push({type: 'code', value: match[2], language: match[1] || 'code'});
    last = match.index + match[0].length;
  }
  if (last < message.content.length) parts.push({type: 'text', value: message.content.slice(last)});
  const toggleCode = (index: number) => setExpandedCode(current => current.includes(index) ? current.filter(item => item !== index) : [...current, index]);
  const copyText = (value: string) => { Clipboard.setString(value); };
  return (
    <View style={[styles.messageRow, isUser && styles.userMessageRow]}>
      {!isUser ? <Image source={require("./assets/max-ai-icon.png")} style={styles.assistantAvatar} resizeMode="cover" /> : null}
      <View style={[styles.messageBubble, isUser ? styles.userBubble : styles.assistantBubble]}>
        {parts.map((part, index) => part.type === 'code' ? (
          <View key={index} style={styles.codeCard}>
            <View style={styles.codeHeader}>
              <Text style={styles.codeLanguage}>{part.language}</Text>
              <Pressable onPress={() => { copyText(part.value); }} style={styles.codeCopyButton}><Text style={styles.codeCopyText}>Copy</Text></Pressable>
            </View>
            {part.value.split('\n').length > 10 && !expandedCode.includes(index) ? (
              <Pressable onPress={() => toggleCode(index)} style={styles.codeCollapsed}><Text style={styles.codePreview} numberOfLines={3}>{part.value}</Text><Text style={styles.codeExpand}>Show code · {part.value.split('\n').length} lines</Text></Pressable>
            ) : (
              <Text selectable style={styles.codeText}>{part.value}</Text>
            )}
            {part.value.split('\n').length > 10 && expandedCode.includes(index) ? <Pressable onPress={() => toggleCode(index)}><Text style={styles.codeExpand}>Collapse code</Text></Pressable> : null}
          </View>
        ) : part.value ? <Text selectable style={styles.messageText}>{part.value}</Text> : null)}
        {!isUser && message.content ? <Pressable onPress={onCopy} style={styles.messageCopy}><Text style={styles.messageCopyText}>Copy message</Text></Pressable> : null}
        {message.files?.length ? (
          <View style={styles.messageFiles}>
            {message.files.map(file => (
              <Pressable key={file.id} style={styles.messageFileCard} onPress={() => onOpenFile(file)}>
                <Text style={styles.messageFileIcon}>▤</Text>
                <View style={styles.messageFileCopy}>
                  <Text numberOfLines={1} style={styles.messageFileName}>{file.name}</Text>
                  <Text style={styles.messageFileMeta}>{file.type === 'application/pdf' ? 'PDF document' : 'Document'} · {(file.sizeBytes / 1024).toFixed(0)} KB</Text>
                </View>
                <Text style={styles.messageFileOpen}>↗</Text>
              </Pressable>
            ))}
          </View>
        ) : null}
        {message.attachments?.length ? (
          <View style={styles.messageAttachments}>
            {message.attachments.map(attachment => (
              <Pressable key={attachment.id} onPress={() => onPreview(attachment)}>
                <Image source={{uri: attachment.url}} style={styles.messageAttachmentImage} />
                <Text numberOfLines={1} style={styles.attachmentName}>{attachment.name}</Text>
              </Pressable>
            ))}
          </View>
        ) : null}
      </View>
    </View>
  );
}

function GuestSettingsScreen({
  onBack,
  onSignIn,
  onSignUp,
}: {
  onBack: () => void;
  onSignIn: () => void;
  onSignUp: () => void;
}): React.JSX.Element {
  return (
    <View style={styles.settingsScreen}>
      <View style={styles.settingsHeading}>
        <Pressable onPress={onBack}><Text style={styles.backText}>‹  Back</Text></Pressable>
        <Text style={styles.settingsTitle}>Settings</Text>
      </View>
      <View style={styles.profileCard}>
        <Image source={require("./assets/max-ai-icon.png")} style={styles.profileAvatar} resizeMode="contain" />
        <Text style={styles.profileName}>Guest mode</Text>
        <Text style={styles.accountEmail}>Sign in to access your MAX Account settings.</Text>
      </View>
      <Pressable style={styles.signOutButton} onPress={onSignIn}>
        <Text style={styles.signOutText}>Log in</Text>
      </Pressable>
      <Pressable style={styles.settingsButton} onPress={onSignUp}>
        <Text style={styles.settingsButtonText}>Create an account</Text>
      </Pressable>
    </View>
  );
}

function SettingsScreen({
  user,
  onBack,
  notificationsEnabled,
  notificationsBusy,
  onToggleNotifications,
  onSignOut,
}: {
  user: MaxUser;
  notificationsEnabled: boolean;
  notificationsBusy: boolean;
  onToggleNotifications: (enabled: boolean) => void;
  onBack: () => void;
  onSignOut: () => void;
}): React.JSX.Element {
  return (
    <ScrollView style={styles.settingsScreen} contentContainerStyle={styles.settingsContent}>
      <View style={styles.settingsHeading}>
        <Pressable onPress={onBack}><Text style={styles.backText}>‹  Back</Text></Pressable>
        <Text style={styles.settingsTitle}>Settings</Text>
      </View>
      <View style={styles.profileCard}>
        {user.picture ? <Image source={{uri: user.picture}} style={styles.profileAvatar} /> : <View style={styles.profileAvatarFallback}><Text style={styles.profileAvatarText}>{initials(user.name)}</Text></View>}
        <Text style={styles.profileName}>{user.name}</Text>
        <Text style={styles.accountEmail}>{user.email}</Text>
      </View>
      <Text style={styles.sectionLabel}>ACCOUNT</Text>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>MAX Account</Text><Text style={styles.settingValue}>Manage your signed-in identity and account details.</Text></View><Text style={styles.settingChevron}>›</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Subscription</Text><Text style={styles.settingValue}>Plan and billing controls will appear here when enabled for mobile.</Text></View><Text style={styles.settingStatus}>Coming soon</Text></View>
      <Text style={styles.sectionLabel}>PREFERENCES</Text>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Background notifications</Text><Text style={styles.settingValue}>Keep MAX notifications active while the app is in the background.</Text></View><Switch value={notificationsEnabled} onValueChange={onToggleNotifications} disabled={notificationsBusy} trackColor={{false: COLORS.border, true: '#315E91'}} thumbColor={notificationsEnabled ? COLORS.accent : '#AAB2BD'} /></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Personalization</Text><Text style={styles.settingValue}>Personal response preferences are not yet configurable in this Android build.</Text></View><Text style={styles.settingStatus}>Coming soon</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Appearance</Text><Text style={styles.settingValue}>MAX currently follows its dark mobile appearance.</Text></View><Text style={styles.settingStatus}>Dark</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Voice</Text><Text style={styles.settingValue}>Voice conversation settings will be available when native voice is connected.</Text></View><Text style={styles.settingStatus}>Coming soon</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Connected apps</Text><Text style={styles.settingValue}>Manage services linked to your MAX Account.</Text></View><Text style={styles.settingStatus}>Unavailable</Text></View>
      <Text style={styles.sectionLabel}>DATA & PRIVACY</Text>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Memory</Text><Text style={styles.settingValue}>Memory controls are not yet available in this mobile settings screen.</Text></View><Text style={styles.settingStatus}>Coming soon</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Conversations</Text><Text style={styles.settingValue}>Your conversations are available from the chat sidebar.</Text></View><Text style={styles.settingChevron}>›</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Privacy & security</Text><Text style={styles.settingValue}>Account security is managed by MAX Auth.</Text></View><Text style={styles.settingChevron}>›</Text></View>
      <Text style={styles.sectionLabel}>MORE</Text>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Devices</Text><Text style={styles.settingValue}>Device management is not yet available in this build.</Text></View><Text style={styles.settingStatus}>Coming soon</Text></View>
      <View style={styles.settingRow}><View style={styles.settingCopy}><Text style={styles.settingName}>Help & support</Text><Text style={styles.settingValue}>Get help with MAX AI and the mobile app.</Text></View><Text style={styles.settingChevron}>›</Text></View>
      <Pressable style={styles.signOutButton} onPress={onSignOut}><Text style={styles.signOutText}>Sign out</Text></Pressable>
    </ScrollView>
  );
}

export default function App(): React.JSX.Element {
  return <AppRoot />;
}

const styles = StyleSheet.create({
  app: {flex: 1, backgroundColor: COLORS.background},
  centered: {flex: 1, backgroundColor: COLORS.background, alignItems: 'center', justifyContent: 'center', gap: 16},
  welcome: {flex: 1, backgroundColor: COLORS.background, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 32},
  headerLogo: {width: 30, height: 30},
  headerBrandText: {fontSize: 16, color: COLORS.text, fontWeight: '700', letterSpacing: 0.15},
  guestActions: {flexDirection: 'row', gap: 10, paddingHorizontal: 8, paddingBottom: 8},
  guestButton: {flex: 1, minHeight: 48, borderRadius: 14, backgroundColor: '#FFFFFF', alignItems: 'center', justifyContent: 'center'},
  guestButtonPrimary: {backgroundColor: '#2563EB'},
  guestButtonText: {fontSize: 15, fontWeight: '700', color: '#111827'},
  guestButtonPrimaryText: {fontSize: 15, fontWeight: '700', color: '#FFFFFF'},
  brandTitle: {fontSize: 28, fontWeight: '800', color: COLORS.text, letterSpacing: 1},
  welcomeDescription: {fontSize: 15, lineHeight: 23, color: COLORS.muted, textAlign: 'center', marginTop: 12, marginBottom: 28, maxWidth: 300},
  primaryButton: {backgroundColor: COLORS.accent, borderRadius: 14, paddingVertical: 15, paddingHorizontal: 24, minWidth: '100%', alignItems: 'center'},
  primaryButtonText: {fontSize: 15, fontWeight: '700', color: '#08111D'},
  smallMuted: {fontSize: 12, color: COLORS.muted, marginTop: 18},
  errorText: {fontSize: 13, color: COLORS.danger, textAlign: 'center', marginTop: 14},
  mutedText: {fontSize: 13, color: COLORS.muted},
  header: {height: 58, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 14, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: COLORS.border},
  headerIcon: {width: 40, height: 40, borderRadius: 12, alignItems: 'center', justifyContent: 'center'},
  headerIconText: {fontSize: 22, color: COLORS.text},
  headerBrand: {flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8},
  headerTitle: {fontSize: 16, fontWeight: '800', letterSpacing: 0.8, color: COLORS.text},
  chatArea: {flex: 1},
  emptyState: {flex: 1, justifyContent: 'center', alignItems: 'center', paddingHorizontal: 24, paddingBottom: 40},
  orbWrap: {width: 176, height: 176, marginBottom: 26, borderRadius: 88, overflow: 'hidden', alignItems: 'center', justifyContent: 'center', backgroundColor: 'transparent', elevation: 10, shadowColor: '#3B82F6', shadowOpacity: 0.24, shadowRadius: 24, shadowOffset: {width: 0, height: 0}},
  orbVideo: {width: '100%', height: '100%'},
  greeting: {fontSize: 15, color: COLORS.accent, fontWeight: '600', marginBottom: 12},
  emptyTitle: {fontSize: 25, lineHeight: 32, fontWeight: '700', color: COLORS.text, textAlign: 'center', marginBottom: 22},
  rotatingPrompt: {flexDirection: 'row', alignItems: 'center', borderWidth: 1, borderColor: COLORS.border, backgroundColor: COLORS.surface, borderRadius: 15, paddingVertical: 14, paddingHorizontal: 16, width: '100%'},
  promptText: {fontSize: 14, color: COLORS.text, flex: 1},
  promptArrow: {fontSize: 18, color: COLORS.accent},
  messageList: {paddingHorizontal: 14, paddingTop: 18, paddingBottom: 24, gap: 18},
  messageRow: {flexDirection: 'row', alignItems: 'flex-start', gap: 9, maxWidth: '100%'},
  userMessageRow: {justifyContent: 'flex-end'},
  assistantAvatar: {width: 28, height: 28, borderRadius: 9, marginTop: 2},
  messageBubble: {maxWidth: '86%', paddingVertical: 11, paddingHorizontal: 13, borderRadius: 16},
  userBubble: {backgroundColor: COLORS.userBubble, borderTopRightRadius: 5},
  assistantBubble: {backgroundColor: COLORS.surface, borderTopLeftRadius: 5},
  messageText: {fontSize: 15, lineHeight: 23, color: COLORS.text},
  messageCopy: {alignSelf: 'flex-start', marginTop: 10, paddingVertical: 5, paddingHorizontal: 2},
  messageCopyText: {fontSize: 12, color: COLORS.muted},
  codeCard: {marginVertical: 7, borderRadius: 11, borderWidth: 1, borderColor: COLORS.border, backgroundColor: '#080B10', overflow: 'hidden', minWidth: 210},
  codeHeader: {minHeight: 38, paddingHorizontal: 11, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', backgroundColor: '#171C24', borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: COLORS.border},
  codeLanguage: {fontSize: 11, color: COLORS.muted, textTransform: 'uppercase', fontWeight: '700'},
  codeCopyButton: {paddingVertical: 6, paddingHorizontal: 10, borderRadius: 7, backgroundColor: '#293443'},
  codeCopyText: {fontSize: 11, color: COLORS.text, fontWeight: '600'},
  codeText: {fontSize: 12, lineHeight: 18, color: '#D9E5F5', padding: 11, fontFamily: Platform.OS === 'ios' ? 'Menlo' : 'monospace'},
  codeCollapsed: {padding: 10},
  codePreview: {fontSize: 11, lineHeight: 16, color: '#AEBBCB', fontFamily: Platform.OS === 'ios' ? 'Menlo' : 'monospace'},
  codeExpand: {fontSize: 11, color: COLORS.accent, marginTop: 8, fontWeight: '600'},
  activityRow: {flexDirection: 'row', alignItems: 'center', gap: 9, paddingLeft: 36, paddingTop: 4},
  activityCopy: {flex: 1, gap: 5},
  activityText: {fontSize: 12, color: COLORS.muted},
  activityProgressTrack: {height: 3, maxWidth: 180, borderRadius: 3, backgroundColor: COLORS.border, overflow: 'hidden'},
  activityProgressFill: {height: 3, borderRadius: 3, backgroundColor: COLORS.accent},
  activityLogo: {width: 22, height: 22, borderRadius: 6},
  composerWrap: {paddingHorizontal: 12, paddingTop: 9, paddingBottom: 8, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: COLORS.border},
  attachmentStrip: {flexDirection: 'row', flexWrap: 'wrap', gap: 8, paddingBottom: 9, alignItems: 'center'},
  documentStrip: {flexDirection: 'row', flexWrap: 'wrap', gap: 7, paddingBottom: 9, alignItems: 'center'},
  pickedDocument: {maxWidth: '82%', flexDirection: 'row', alignItems: 'center', backgroundColor: COLORS.surfaceRaised, borderRadius: 9, paddingVertical: 7, paddingLeft: 9, paddingRight: 4},
  pickedDocumentName: {maxWidth: 220, color: COLORS.text, fontSize: 11},
  removeDocument: {paddingHorizontal: 5, paddingVertical: 2},
  documentButtonText: {fontSize: 18, color: COLORS.muted},
  messageFiles: {marginTop: 8, gap: 7},
  messageFileCard: {minWidth: 190, maxWidth: 250, flexDirection: 'row', alignItems: 'center', gap: 9, padding: 9, borderRadius: 10, backgroundColor: COLORS.surfaceRaised},
  messageFileIcon: {fontSize: 20, color: COLORS.accent},
  messageFileCopy: {flex: 1},
  messageFileName: {fontSize: 12, color: COLORS.text, fontWeight: '600'},
  messageFileMeta: {fontSize: 10, color: COLORS.muted, marginTop: 3},
  messageFileOpen: {fontSize: 16, color: COLORS.accent},
  pickedImageWrap: {width: 62, height: 62, borderRadius: 10, overflow: 'visible'},
  pickedImage: {width: 62, height: 62, borderRadius: 10, backgroundColor: COLORS.surfaceRaised},
  removePickedImage: {position: 'absolute', right: -6, top: -6, width: 22, height: 22, borderRadius: 11, backgroundColor: '#343B46', alignItems: 'center', justifyContent: 'center'},
  removePickedImageText: {fontSize: 17, color: COLORS.text, lineHeight: 20},
  uploadingText: {fontSize: 11, color: COLORS.muted},
  attachButton: {width: 36, height: 38, alignItems: 'center', justifyContent: 'center'},
  attachButtonText: {fontSize: 25, color: COLORS.muted, lineHeight: 30},
  messageAttachments: {marginTop: 8, gap: 7},
  messageAttachmentImage: {width: 190, height: 145, borderRadius: 10, backgroundColor: COLORS.surfaceRaised},
  attachmentName: {fontSize: 10, color: COLORS.muted, marginTop: 4, maxWidth: 190},
  imagePreviewBackdrop: {flex: 1, backgroundColor: 'rgba(0,0,0,0.94)', alignItems: 'center', justifyContent: 'center', padding: 20},
  imagePreviewClose: {position: 'absolute', right: 18, top: 38, zIndex: 2, padding: 8},
  imagePreviewFull: {width: '100%', height: '78%'},
  imagePreviewName: {fontSize: 13, color: COLORS.text, marginTop: 12},
  composer: {minHeight: 52, maxHeight: 140, flexDirection: 'row', alignItems: 'flex-end', borderWidth: 1, borderColor: COLORS.border, borderRadius: 18, backgroundColor: COLORS.surface, padding: 7},
  input: {flex: 1, color: COLORS.text, fontSize: 15, maxHeight: 120, paddingHorizontal: 9, paddingTop: 9, paddingBottom: 8},
  sendButton: {width: 38, height: 38, borderRadius: 13, backgroundColor: COLORS.accent, alignItems: 'center', justifyContent: 'center'},
  sendButtonDisabled: {opacity: 0.45},
  sendButtonText: {fontSize: 23, fontWeight: '700', color: '#08111D', lineHeight: 27},
  disclaimer: {fontSize: 10, color: COLORS.muted, textAlign: 'center', marginTop: 7},
  toast: {position: 'absolute', left: 16, right: 16, bottom: 90, backgroundColor: '#242A33', padding: 12, borderRadius: 12},
  toastText: {color: COLORS.text, fontSize: 13, textAlign: 'center'},
  modalBackdrop: {flex: 1, flexDirection: 'row', backgroundColor: 'rgba(0,0,0,0.58)'},
  modalDismiss: {flex: 1},
  drawer: {width: '84%', maxWidth: 360, backgroundColor: COLORS.surface, paddingTop: Platform.OS === 'android' ? 34 : 54, paddingHorizontal: 15, paddingBottom: 16},
  drawerHeader: {height: 42, flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12},
  drawerBrand: {flexDirection: 'row', alignItems: 'center', gap: 8},
  drawerLogo: {width: 25, height: 25},
  drawerTitle: {fontSize: 16, fontWeight: '800', color: COLORS.text},
  closeText: {fontSize: 28, color: COLORS.muted, paddingHorizontal: 8},
  newChatButton: {borderWidth: 1, borderColor: COLORS.border, borderRadius: 12, padding: 13, marginBottom: 22},
  newChatText: {color: COLORS.text, fontSize: 14, fontWeight: '600'},
  sectionLabel: {fontSize: 10, letterSpacing: 1.2, fontWeight: '700', color: COLORS.muted, marginBottom: 10, marginTop: 10},
  emptyHistory: {fontSize: 13, color: COLORS.muted, paddingVertical: 12},
  conversationItem: {paddingVertical: 11, paddingHorizontal: 10, borderRadius: 10},
  conversationSelected: {backgroundColor: COLORS.surfaceRaised},
  conversationText: {fontSize: 13, color: COLORS.text},
  drawerFooter: {borderTopWidth: 1, borderTopColor: COLORS.border, paddingTop: 13},
  accountRow: {flexDirection: 'row', alignItems: 'center', gap: 10, paddingVertical: 8},
  avatar: {width: 36, height: 36, borderRadius: 18},
  avatarFallback: {width: 36, height: 36, borderRadius: 18, backgroundColor: '#293A50', alignItems: 'center', justifyContent: 'center'},
  avatarInitials: {fontSize: 12, color: COLORS.text, fontWeight: '700'},
  accountCopy: {flex: 1},
  accountName: {fontSize: 13, color: COLORS.text, fontWeight: '600'},
  accountEmail: {fontSize: 11, color: COLORS.muted, marginTop: 3},
  chevron: {fontSize: 23, color: COLORS.muted},
  settingsButton: {paddingVertical: 12, paddingHorizontal: 10},
  settingsButtonText: {fontSize: 13, color: COLORS.muted},
  settingsScreen: {flex: 1, paddingHorizontal: 18},
  settingsContent: {paddingTop: 18, paddingBottom: 34},
  settingsHeading: {flexDirection: 'row', alignItems: 'center', gap: 18, marginBottom: 24},
  backText: {fontSize: 14, color: COLORS.accent},
  settingsTitle: {fontSize: 20, color: COLORS.text, fontWeight: '700'},
  profileCard: {alignItems: 'center', padding: 22, backgroundColor: COLORS.surface, borderRadius: 16, marginBottom: 24},
  profileAvatar: {width: 64, height: 64, borderRadius: 32, marginBottom: 12},
  profileAvatarFallback: {width: 64, height: 64, borderRadius: 32, backgroundColor: '#293A50', alignItems: 'center', justifyContent: 'center', marginBottom: 12},
  profileAvatarText: {fontSize: 20, color: COLORS.text, fontWeight: '700'},
  profileName: {fontSize: 16, color: COLORS.text, fontWeight: '700'},
  settingRow: {flexDirection: 'row', alignItems: 'center', paddingVertical: 15, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: COLORS.border, gap: 12},
  settingCopy: {flex: 1, gap: 5},
  settingName: {fontSize: 14, color: COLORS.text, fontWeight: '600'},
  settingValue: {fontSize: 12, color: COLORS.muted, lineHeight: 17},
  settingChevron: {fontSize: 22, color: COLORS.muted},
  settingStatus: {fontSize: 10, color: COLORS.muted, fontWeight: '600'},
  signOutButton: {marginTop: 28, padding: 14, borderRadius: 12, borderWidth: 1, borderColor: '#693D43', alignItems: 'center'},
  signOutText: {color: COLORS.danger, fontSize: 14, fontWeight: '600'},
});
