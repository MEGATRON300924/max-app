export type MessageRole = 'user' | 'assistant' | 'system';

export interface ChatFileAttachment {
  id: string;
  name: string;
  type: string;
  sizeBytes: number;
}

export interface ChatRichBlock {
  type: string;
  [key: string]: unknown;
}

export interface ChatMessage {
  id: string;
  serverMessageId?: string;
  role: MessageRole;
  content: string;
  displayContent?: string;
  createdAt?: string;
  attachments?: ChatAttachment[];
  files?: ChatFileAttachment[];
  richBlocks?: ChatRichBlock[];
}

export interface ChatAttachment {
  id: string;
  name: string;
  type: string;
  sizeBytes: number;
  url: string;
  width?: number;
  height?: number;
}

export interface Conversation {
  id: string;
  title: string;
  updatedAt?: string;
}

export type MaxActivity =
  | {kind: 'thinking'; label?: string}
  | {kind: 'working'; label?: string; filename?: string; progress?: number}
  | {kind: 'connecting_to_max_home'; label?: string}
  | {kind: 'error'; label?: string};

export interface MaxUser {
  id: string;
  name: string;
  email: string;
  picture?: string;
  betaTesterApproved: boolean;
}

export interface StreamHandlers {
  onText: (text: string) => void;
  onCompleted?: (metadata: Record<string, unknown>) => void;
  onActivity?: (activity: MaxActivity) => void;
  onRichBlock?: (block: ChatRichBlock) => void;
}
