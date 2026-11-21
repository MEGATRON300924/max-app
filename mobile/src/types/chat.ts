export type MessageRole = 'user' | 'assistant' | 'system';

export interface ChatFileAttachment {\n  id: string;\n  name: string;\n  type: string;\n  sizeBytes: number;\n}\n\nexport interface ChatMessage {
  id: string;
  role: MessageRole;
  content: string;
  createdAt?: string;
  attachments?: ChatAttachment[];\n  files?: ChatFileAttachment[];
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
}
