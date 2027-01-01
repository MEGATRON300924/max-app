import {AppConfig, apiUrl} from '../config/appConfig';
import type {Conversation, MaxActivity, StreamHandlers} from '../types/chat';
import {maxAuth} from './authService';

export class MaxApiError extends Error {
  readonly statusCode?: number;

  constructor(message: string, statusCode?: number) {
    super(message);
    this.name = 'MaxApiError';
    this.statusCode = statusCode;
  }
}

type JsonMap = Record<string, unknown>;

function asMap(value: unknown): JsonMap {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? value as JsonMap
    : {};
}

function unwrapData(value: unknown): unknown {
  const root = asMap(value);
  return Object.prototype.hasOwnProperty.call(root, 'data') ? root.data : value;
}

function errorMessage(value: unknown, fallback: string): string {
  const root = asMap(value);
  const error = asMap(root.error);
  const message = error.message ?? root.message ?? root.error;
  return typeof message === 'string' && message.trim() ? message : fallback;
}

function normalizeConversation(value: unknown): Conversation | null {
  const item = asMap(value);
  const id = String(item.id ?? item.conversationId ?? item.conversation_id ?? '');
  if (!id) return null;
  return {
    id,
    title: String(item.title ?? item.name ?? 'New chat'),
    updatedAt: typeof item.updatedAt === 'string'
      ? item.updatedAt
      : typeof item.updated_at === 'string' ? item.updated_at : undefined,
  };
}

export function normalizeActivity(value: unknown, eventName = ''): MaxActivity | null {
  const item = asMap(value);
  const event = eventName.toLowerCase();
  const service = String(item.service ?? item.target ?? item.integration ?? '').toLowerCase();
  const status = String(item.status ?? '').toLowerCase();
  if (event === 'connection_status' && service.includes('max_home')
      && (status === 'connecting' || status === 'working')) {
    return {kind: 'connecting_to_max_home', label: typeof item.label === 'string' ? item.label : undefined};
  }
  const rawKind = event === 'tool_progress'
    ? 'tool_progress'
    : String(item.kind ?? item.type ?? item.status ?? event).toLowerCase();
  const label = typeof item.label === 'string' ? item.label : undefined;

  if (rawKind === 'thinking') return {kind: 'thinking', label};
  if (rawKind === 'working' || rawKind === 'tool_progress') {
    const progress = typeof item.progress === 'number'
      ? Math.max(0, Math.min(100, item.progress))
      : undefined;
    return {
      kind: 'working',
      label,
      filename: typeof item.filename === 'string' ? item.filename : undefined,
      progress,
    };
  }
  if (rawKind === 'connecting_to_max_home' || rawKind === 'max_home_connecting') {
    return {kind: 'connecting_to_max_home', label};
  }
  if (rawKind === 'error') return {kind: 'error', label};
  return null;
}

export class SseParser {
  private pending = '';
  private eventName = 'message';
  private dataLines: string[] = [];

  push(chunk: string, final = false): Array<{name: string; data: string}> {
    this.pending += chunk;
    const lines = this.pending.split(/\r?\n/);
    this.pending = final ? '' : (lines.pop() ?? '');

    const events: Array<{name: string; data: string}> = [];
    const flush = () => {
      if (this.dataLines.length > 0) {
        events.push({name: this.eventName, data: this.dataLines.join('\n')});
      }
      this.eventName = 'message';
      this.dataLines = [];
    };

    for (const line of lines) {
      if (line === '') {
        flush();
      } else if (line.startsWith(':')) {
        continue;
      } else if (line.startsWith('event:')) {
        this.eventName = line.slice(6).trim();
      } else if (line.startsWith('data:')) {
        this.dataLines.push(line.slice(5).replace(/^ /, ''));
      }
    }
    if (final) flush();
    return events;
  }
}

function decodeEventData(raw: string): unknown {
  try {
    return JSON.parse(raw) as unknown;
  } catch {
    return raw;
  }
}

function asMapList(value: unknown): JsonMap[] {
  if (Array.isArray(value)) return value.map(asMap).filter(item => Object.keys(item).length > 0);
  const root = asMap(value);
  for (const key of ['items', 'memberships', 'projects', 'announcements', 'assignments', 'timetable']) {
    if (Array.isArray(root[key])) return (root[key] as unknown[]).map(asMap);
  }
  return [];
}

export class MaxApi {
  private headers(token: string): Record<string, string> {
    return {
      Accept: 'application/json',
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    };
  }

  private async request(path: string, init: RequestInit = {}): Promise<unknown> {
    let token = await maxAuth.getAccessToken();
    const send = (accessToken: string) => fetch(apiUrl(AppConfig.backendBase, path), {
      ...init,
      headers: {
        ...(init.headers as Record<string, string> | undefined),
        ...this.headers(accessToken),
      },
    });
    let response = await send(token);
    if (response.status === 401) {
      token = await maxAuth.refreshAfterUnauthorized(token);
      response = await send(token);
    }
    const payload: unknown = await response.json().catch(() => ({}));
    if (!response.ok) {
      throw new MaxApiError(
        errorMessage(payload, `MAX request failed (${response.status}).`),
        response.status,
      );
    }
    return unwrapData(payload);
  }

  private async authRequest(path: string, init: RequestInit = {}): Promise<unknown> {
    let token = await maxAuth.getAccessToken();
    const send = (accessToken: string) => fetch(apiUrl(AppConfig.authBase, path), {
      ...init,
      headers: {
        ...(init.headers as Record<string, string> | undefined),
        ...this.headers(accessToken),
      },
    });
    let response = await send(token);
    if (response.status === 401) {
      token = await maxAuth.refreshAfterUnauthorized(token);
      response = await send(token);
    }
    const payload: unknown = await response.json().catch(() => ({}));
    if (!response.ok) {
      throw new MaxApiError(
        errorMessage(payload, `MAX Auth request failed (${response.status}).`),
        response.status,
      );
    }
    return unwrapData(payload);
  }

  async subscriptionMe(): Promise<JsonMap> {
    return asMap(await this.authRequest('subscriptions/me'));
  }

  async maxCodeSummary(): Promise<JsonMap> {
    return asMap(await this.authRequest('subscriptions/max-code'));
  }

  async schoolMemberships(): Promise<JsonMap[]> {
    return asMapList(await this.request('schools'));
  }

  async schoolAnnouncements(schoolId: string): Promise<JsonMap[]> {
    return asMapList(await this.request(`schools/${encodeURIComponent(schoolId)}/announcements`));
  }

  async schoolAssignments(schoolId: string): Promise<JsonMap[]> {
    return asMapList(await this.request(`schools/${encodeURIComponent(schoolId)}/assignments`));
  }

  async schoolTimetable(schoolId: string): Promise<JsonMap[]> {
    return asMapList(await this.request(`schools/${encodeURIComponent(schoolId)}/timetable`));
  }

  async maxCodeProjects(): Promise<JsonMap[]> {
    return asMapList(await this.request('projects'));
  }

  async maxCodeProject(projectId: string): Promise<JsonMap> {
    return asMap(await this.request(`projects/${encodeURIComponent(projectId)}`));
  }

  async createMaxCodeProject(name: string): Promise<JsonMap> {
    return asMap(await this.request('projects', {
      method: 'POST',
      body: JSON.stringify({name}),
    }));
  }

  async connectedAccounts(): Promise<JsonMap[]> {
    const result = asMap(await this.authRequest('connected-accounts'));
    return asMapList(result.accounts);
  }

  async unlinkConnectedAccount(accountId: string): Promise<void> {
    await this.authRequest(`connected-accounts/${encodeURIComponent(accountId)}`, {
      method: 'DELETE',
    });
  }

  async accountProfile(): Promise<JsonMap> {
    return asMap(await this.authRequest('oauth/userinfo'));
  }

  async maxAuthIntegrationCatalog(): Promise<JsonMap> {
    return asMap(await this.authRequest('integrations/catalog'));
  }

  async maxAuthNotifications(): Promise<JsonMap> {
    return asMap(await this.authRequest('notifications?page=1&limit=50'));
  }

  async markMaxAuthNotificationRead(notificationId: string): Promise<void> {
    await this.authRequest(`notifications/${encodeURIComponent(notificationId)}/read`, {method: 'PATCH'});
  }

  async maxCodeCatalog(): Promise<JsonMap> {
    return asMap(await this.authRequest('subscriptions/max-code/catalog'));
  }

  async maxCodeCheckout(product: 'STANDALONE' | 'ADDON'): Promise<JsonMap> {
    return asMap(await this.authRequest('subscriptions/max-code/checkout', {
      method: 'POST',
      body: JSON.stringify({product}),
    }));
  }

  async maxCodeProjectFile(projectId: string, fileId: string): Promise<JsonMap> {
    return asMap(await this.request(`projects/${encodeURIComponent(projectId)}/files/${encodeURIComponent(fileId)}`));
  }

  async saveMaxCodeProjectFile(projectId: string, input: {path: string; content: string; mimeType?: string}): Promise<JsonMap> {
    return asMap(await this.request(`projects/${encodeURIComponent(projectId)}/files`, {
      method: 'PUT',
      body: JSON.stringify(input),
    }));
  }

  async deleteMaxCodeProjectFile(projectId: string, fileId: string): Promise<void> {
    await this.request(`projects/${encodeURIComponent(projectId)}/files/${encodeURIComponent(fileId)}`, {method: 'DELETE'});
  }

  async exportMaxCodeProject(projectId: string): Promise<JsonMap> {
    return asMap(await this.request(`projects/${encodeURIComponent(projectId)}/export`));
  }

  async generateMaxCodeProjectTask(projectId: string, prompt: string, codingMode = true): Promise<JsonMap> {
    return asMap(await this.request(`projects/${encodeURIComponent(projectId)}/generate`, {
      method: 'POST',
      body: JSON.stringify({prompt, codingMode}),
    }));
  }

  async maxCodeGenerationJobs(projectId: string): Promise<JsonMap[]> {
    return asMapList(await this.request(`projects/${encodeURIComponent(projectId)}/generation-jobs`));
  }

  async maxCodeGenerationJob(projectId: string, jobId: string): Promise<JsonMap> {
    return asMap(await this.request(`projects/${encodeURIComponent(projectId)}/generation-jobs/${encodeURIComponent(jobId)}`));
  }

  async startMaxCodeAndroidBuild(projectId: string, format: 'APK' | 'AAB'): Promise<JsonMap> {
    return asMap(await this.request(`projects/builds/${encodeURIComponent(projectId)}`, {
      method: 'POST',
      body: JSON.stringify({format}),
    }));
  }

  async maxCodeBuildHistory(projectId: string): Promise<JsonMap[]> {
    return asMapList(await this.request(`projects/builds/${encodeURIComponent(projectId)}/history`));
  }

  async maxCodeBuildJob(jobId: string): Promise<JsonMap> {
    return asMap(await this.request(`projects/builds/jobs/${encodeURIComponent(jobId)}`));
  }

  async cancelMaxCodeBuild(jobId: string): Promise<JsonMap> {
    return asMap(await this.request(`projects/builds/jobs/${encodeURIComponent(jobId)}/cancel`, {method: 'POST'}));
  }

  async createMaxCodeExecutionJob(workspaceId: string, runtime: 'NODE' | 'PYTHON', operation: 'INSTALL' | 'BUILD' | 'TEST' | 'LINT' | 'TYPECHECK', idempotencyKey: string): Promise<JsonMap> {
    return asMap(await this.request(`code-execution/workspaces/${encodeURIComponent(workspaceId)}/jobs`, {
      method: 'POST',
      headers: {'Idempotency-Key': idempotencyKey},
      body: JSON.stringify({runtime, operation}),
    }));
  }

  async maxCodeExecutionJob(jobId: string): Promise<JsonMap> {
    return asMap(await this.request(`code-execution/jobs/${encodeURIComponent(jobId)}`));
  }

  async cancelMaxCodeExecutionJob(jobId: string): Promise<JsonMap> {
    return asMap(await this.request(`code-execution/jobs/${encodeURIComponent(jobId)}/cancel`, {method: 'POST'}));
  }

  async saveGmailDraft(conversationId: string, input: {
    to: string; cc?: string; bcc?: string; subject?: string; body: string;
    draftId?: string; messageId: string;
  }): Promise<JsonMap> {
    return asMap(await this.request(`conversations/${encodeURIComponent(conversationId)}/gmail/drafts`, {
      method: 'POST',
      body: JSON.stringify(input),
    }));
  }

  async sendGmailMessage(conversationId: string, input: {
    to: string; cc?: string; bcc?: string; subject?: string; body: string;
    draftId: string; messageId: string;
  }): Promise<JsonMap> {
    return asMap(await this.request(`conversations/${encodeURIComponent(conversationId)}/gmail/send`, {
      method: 'POST',
      body: JSON.stringify(input),
    }));
  }

  async registerDevice(externalDeviceId: string): Promise<{
    deviceId: string;
    sessionKey: string;
    expiresAt: string;
  }> {
    const result = asMap(await this.request('devices/register', {
      method: 'POST',
      body: JSON.stringify({
        deviceType: 'mobile',
        platform: 'android',
        deviceId: externalDeviceId,
        deviceName: 'MAX AI Android',
        appVersion: '1.0.0',
        capabilities: {
          appId: 'com.maxai.ttfl',
          backgroundNotifications: true,
          eventStream: 'sse',
        },
      }),
    }));
    const device = asMap(result.device);
    const session = asMap(result.session);
    const deviceId = String(device.id ?? '');
    const sessionKey = String(session.sessionKey ?? '');
    const expiresAt = String(session.expiresAt ?? '');
    if (!deviceId || sessionKey.length < 32 || !expiresAt) {
      throw new MaxApiError('MAX Backend returned an invalid device registration.');
    }
    return {deviceId, sessionKey, expiresAt};
  }

  async analyzeImage(imageBase64: string, mimeType: string, prompt: string): Promise<string> {
    if (imageBase64.length > 1_800_000) {
      throw new MaxApiError('This image is too large to send for analysis. Choose a smaller image.');
    }
    const result = asMap(await this.request('vision', {
      method: 'POST',
      body: JSON.stringify({imageBase64, mimeType, prompt: prompt.slice(0, 2000) || 'Describe this image.'}),
    }));
    const text = result.text;
    if (typeof text !== 'string' || !text.trim()) {
      throw new MaxApiError('MAX Vision returned no image analysis.');
    }
    return text;
  }


  async uploadCloudFile(input: {
    filename: string;
    mimeType: string;
    contentBase64: string;
  }): Promise<{
    id: string;
    originalName: string;
    mimeType: string;
    sizeBytes: number;
  }> {
    const result = asMap(await this.request('cloud/files', {
      method: 'POST',
      body: JSON.stringify(input),
    }));
    const id = String(result.id ?? '');
    if (!id) throw new MaxApiError('MAX Cloud did not return a saved file ID.');
    return {
      id,
      originalName: String(result.originalName ?? input.filename),
      mimeType: String(result.mimeType ?? input.mimeType),
      sizeBytes: Number(result.sizeBytes ?? 0),
    };
  }


  async analyzeCloudDocument(fileId: string, prompt = 'Summarize this PDF and identify its important details.'): Promise<string> {
    const result = asMap(await this.request(`cloud/files/${encodeURIComponent(fileId)}/analyze`, {
      method: 'POST',
      body: JSON.stringify({prompt}),
    }));
    const text = result.text;
    if (typeof text !== 'string' || !text.trim()) {
      throw new MaxApiError('MAX could not extract useful content from this PDF.');
    }
    return text;
  }

  async signChatImageUpload(conversationId: string, input: {
    filename: string; mimeType: string; sizeBytes: number;
  }): Promise<{
    attachmentId: string; cloudName: string; apiKey: string; timestamp: number;
    signature: string; publicId: string; type: string;
  }> {
    const result = asMap(await this.request(`conversations/${encodeURIComponent(conversationId)}/attachments/sign`, {
      method: 'POST', body: JSON.stringify(input),
    }));
    const required = ['attachmentId', 'cloudName', 'apiKey', 'signature', 'publicId', 'type'];
    if (required.some(key => typeof result[key] !== 'string') || typeof result.timestamp !== 'number') {
      throw new MaxApiError('MAX Backend returned an invalid image upload signature.');
    }
    return {
      attachmentId: String(result.attachmentId),
      cloudName: String(result.cloudName),
      apiKey: String(result.apiKey),
      timestamp: Number(result.timestamp),
      signature: String(result.signature),
      publicId: String(result.publicId),
      type: String(result.type),
    };
  }

  async completeChatImageUpload(conversationId: string, input: {
    attachmentId: string; filename: string; publicId: string; version: number; signature: string;
  }): Promise<import('../types/chat').ChatAttachment> {
    const result = asMap(await this.request(`conversations/${encodeURIComponent(conversationId)}/attachments/complete`, {
      method: 'POST', body: JSON.stringify(input),
    }));
    const id = String(result.id ?? '');
    const url = String(result.url ?? result.secureUrl ?? '');
    if (!id || !url) throw new MaxApiError('MAX could not confirm the uploaded image.');
    return {
      id,
      name: String(result.name ?? input.filename),
      type: String(result.type ?? 'image/jpeg'),
      sizeBytes: Number(result.sizeBytes ?? 0),
      url,
      width: typeof result.width === 'number' ? result.width : undefined,
      height: typeof result.height === 'number' ? result.height : undefined,
    };
  }

  async revokeDevice(deviceId: string): Promise<void> {
    await this.request(`devices/${encodeURIComponent(deviceId)}/revoke`, {method: 'POST'});
  }

  async heartbeatDevice(deviceId: string, sessionKey: string): Promise<void> {
    await this.request(`devices/${encodeURIComponent(deviceId)}/heartbeat`, {
      method: 'POST',
      body: JSON.stringify({sessionKey}),
    });
  }

  async conversations(): Promise<Conversation[]> {
    const result = await this.request('conversations');
    const root = asMap(result);
    const items = Array.isArray(result)
      ? result
      : Array.isArray(root.conversations) ? root.conversations
      : Array.isArray(root.items) ? root.items
      : [];
    return items.map(normalizeConversation).filter((item): item is Conversation => item !== null);
  }

  async createConversation(): Promise<Conversation> {
    const result = await this.request('conversations', {
      method: 'POST',
      body: JSON.stringify({title: 'New chat'}),
    });
    const conversation = normalizeConversation(result);
    if (!conversation) throw new MaxApiError('MAX returned an invalid new conversation.');
    return conversation;
  }

  async conversation(id: string): Promise<JsonMap> {
    const result = await this.request(`conversations/${encodeURIComponent(id)}`);
    return asMap(result);
  }

  async renameConversation(id: string, title: string): Promise<void> {
    await this.request(`conversations/${encodeURIComponent(id)}`, {
      method: 'PATCH',
      body: JSON.stringify({title}),
    });
  }

  async deleteConversation(id: string): Promise<void> {
    await this.request(`conversations/${encodeURIComponent(id)}`, {method: 'DELETE'});
  }

  sendMessage(
    conversationId: string,
    content: string,
    handlers: StreamHandlers,
    deviceId?: string,
    attachmentIds: string[] = [],
    imageContext = '',
    documentContext = '',
    cloudFiles: Array<{id: string; name: string; mimeType: string; sizeBytes: number}> = [],
    codingMode = false,
  ): Promise<void> {
    return new Promise<void>((resolve, reject) => {
      void (async () => {
        try {
          const initialToken = await maxAuth.getAccessToken();
          const sendWithToken = (token: string, canRetry: boolean) => {
            const xhr = new XMLHttpRequest();
            const parser = new SseParser();
            let responseOffset = 0;
            let streamError: Error | null = null;

            const dispatch = (events: Array<{name: string; data: string}>) => {
              for (const event of events) {
                const payload = decodeEventData(event.data);
                if (event.name === 'text_delta') {
                  if (typeof payload === 'string') handlers.onText(payload);
                  else {
                    const text = asMap(payload).text;
                    if (typeof text === 'string') handlers.onText(text);
                  }
                } else if (event.name === 'response_completed') {
                  handlers.onCompleted?.(asMap(payload));
                } else if (event.name === 'rich_block') {
                  const block = asMap(payload);
                  if (typeof block.type === 'string') handlers.onRichBlock?.(block as import('../types/chat').ChatRichBlock);
                } else if (
                  event.name === 'activity'
                  || event.name === 'tool_progress'
                  || event.name === 'connection_status'
                ) {
                  const activity = normalizeActivity(payload, event.name);
                  if (activity) handlers.onActivity?.(activity);
                } else if (event.name === 'response_error') {
                  streamError = new MaxApiError(
                    errorMessage(payload, 'MAX could not complete this response.'),
                  );
                }
              }
            };

            xhr.open(
              'POST',
              apiUrl(
                AppConfig.backendBase,
                `conversations/${encodeURIComponent(conversationId)}/messages/stream`,
              ),
              true,
            );
            xhr.setRequestHeader('Accept', 'text/event-stream');
            xhr.setRequestHeader('Content-Type', 'application/json');
            xhr.setRequestHeader('Authorization', `Bearer ${token}`);
            if (deviceId) xhr.setRequestHeader('X-MAX-Device-ID', deviceId);
            xhr.timeout = 120_000;

            xhr.onprogress = () => {
              const text = xhr.responseText.slice(responseOffset);
              responseOffset = xhr.responseText.length;
              dispatch(parser.push(text));
            };
            xhr.onload = () => {
              if (xhr.status === 401 && canRetry) {
                void maxAuth.refreshAfterUnauthorized(token)
                  .then(refreshedToken => sendWithToken(refreshedToken, false))
                  .catch(error => reject(error instanceof Error ? error : new Error('MAX authentication failed.')));
                return;
              }
              const remaining = xhr.responseText.slice(responseOffset);
              dispatch(parser.push(remaining, true));
              if (xhr.status < 200 || xhr.status >= 300) {
                let payload: unknown = null;
                try {
                  payload = JSON.parse(xhr.responseText) as unknown;
                } catch {
                  payload = null;
                }
                reject(new MaxApiError(
                  errorMessage(payload, `MAX could not send this message (${xhr.status}).`),
                  xhr.status,
                ));
              } else if (streamError) {
                reject(streamError);
              } else {
                resolve();
              }
            };
            xhr.onerror = () => reject(new MaxApiError('Network error while contacting MAX.'));
            xhr.ontimeout = () => reject(new MaxApiError('MAX took too long to respond. Please try again.'));
            xhr.onabort = () => reject(new MaxApiError('The MAX request was cancelled.'));
            xhr.send(JSON.stringify({content, attachmentIds, imageContext, documentContext, cloudFiles, codingMode}));
          };

          sendWithToken(initialToken, true);
        } catch (error) {
          reject(error instanceof Error ? error : new Error('Unable to send your message.'));
        }
      })();
    });
  }
}

export const maxApi = new MaxApi();
