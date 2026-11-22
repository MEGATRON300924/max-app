import {errorCodes, isErrorWithCode, keepLocalCopy, pick, types} from '@react-native-documents/picker';
import RNFS from 'react-native-fs';
import FileViewer from 'react-native-file-viewer';
import {AppConfig, apiUrl} from '../config/appConfig';
import {maxAuth} from './authService';
import {maxApi} from './maxApi';

export type PickedDocument = {
  uri: string;
  name: string;
  type: string;
  sizeBytes: number;
  base64: string;
  textContent: string;
};

export type CloudDocument = {
  id: string;
  name: string;
  type: string;
  sizeBytes: number;
};

const MAX_DOCUMENT_BYTES = 1 * 1024 * 1024;
const MAX_TEXT_CHARS = 30000;
const TEXT_TYPES = new Set([
  'text/plain',
  'text/markdown',
  'text/csv',
  'application/json',
  'text/html',
]);

function localPath(uri: string): string {
  const path = uri.startsWith('file://') ? uri.slice(7) : uri;
  return decodeURIComponent(path);
}

function inferredMimeType(name: string): string {
  const extension = name.split('.').pop()?.toLowerCase();
  const types: Record<string, string> = {pdf: 'application/pdf', txt: 'text/plain', md: 'text/markdown', csv: 'text/csv', json: 'application/json', html: 'text/html', htm: 'text/html'};
  return types[extension || ''] || 'application/octet-stream';
}

function isSupportedDocument(type: string, name: string): boolean {
  return type === 'application/pdf' || isTextDocument(type, name);
}

function isTextDocument(type: string, name: string): boolean {
  const extension = name.split('.').pop()?.toLowerCase();
  return TEXT_TYPES.has(type.toLowerCase())
    || ['txt', 'md', 'csv', 'json', 'html', 'htm'].includes(extension || '');
}

export async function pickChatDocuments(): Promise<PickedDocument[]> {
  try {
    const selected = await pick({
      type: [types.pdf, types.plainText, types.csv, types.json, 'text/markdown', 'text/html'],
      allowMultiSelection: true,
    });
    const files = selected.map(file => ({
      uri: file.uri,
      fileName: file.name || 'document',
    }));
    if (files.length === 0) return [];
    const copies = await keepLocalCopy({
      files: files as [typeof files[number], ...typeof files],
      destination: 'cachesDirectory',
    });
    const prepared: PickedDocument[] = [];
    for (let index = 0; index < selected.length; index += 1) {
      const file = selected[index];
      const copy = copies[index];
      if (!file || !copy || copy.status !== 'success') {
        throw new Error(copy && 'copyError' in copy
          ? copy.copyError || 'Android could not create a local copy of this document.'
          : 'The selected document could not be opened.');
      }
      const uri = copy.localUri;
      const path = localPath(uri);
      const base64 = await RNFS.readFile(path, 'base64');
      const name = file.name || 'document';
      const reportedType = (file.type || '').toLowerCase();
      const type = !reportedType || reportedType === 'application/octet-stream'
        ? inferredMimeType(name)
        : reportedType;
      if (!isSupportedDocument(type, name)) {
        throw new Error('MAX supports PDF, TXT, MD, CSV, JSON and HTML documents.');
      }
      const sizeBytes = Number(file.size || Math.floor(base64.length * 0.75));
      if (sizeBytes <= 0 || sizeBytes > MAX_DOCUMENT_BYTES) {
        throw new Error('Each document must be smaller than 1 MB on this version of MAX.');
      }
      const textContent = isTextDocument(type, name)
        ? (await RNFS.readFile(path, 'utf8')).slice(0, MAX_TEXT_CHARS)
        : '';
      prepared.push({uri, name, type, sizeBytes, base64, textContent});
    }
    return prepared;
  } catch (error) {
    if (isErrorWithCode(error) && error.code === errorCodes.OPERATION_CANCELED) return [];
    throw error;
  }
}

export async function uploadCloudDocument(file: PickedDocument): Promise<CloudDocument> {
  const saved = await maxApi.uploadCloudFile({
    filename: file.name,
    mimeType: file.type,
    contentBase64: file.base64,
  });
  return {
    id: saved.id,
    name: saved.originalName || file.name,
    type: saved.mimeType || file.type,
    sizeBytes: Number(saved.sizeBytes || file.sizeBytes),
  };
}

export async function openCloudDocument(file: CloudDocument): Promise<void> {
  const token = await maxAuth.getAccessToken();
  const response = await fetch(
    apiUrl(AppConfig.backendBase, `cloud/files/${encodeURIComponent(file.id)}/download`),
    {headers: {Authorization: `Bearer ${token}`}},
  );
  if (!response.ok) throw new Error(`MAX Cloud could not download this file (${response.status}).`);
  const blob = await response.blob();
  const base64 = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('MAX could not prepare this file for preview.'));
    reader.onloadend = () => {
      const result = String(reader.result || '');
      const comma = result.indexOf(',');
      if (comma < 0) reject(new Error('MAX received an invalid file response.'));
      else resolve(result.slice(comma + 1));
    };
    reader.readAsDataURL(blob);
  });
  const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, '_').slice(0, 120) || 'max-document';
  const path = `${RNFS.CachesDirectoryPath}/${Date.now()}-${safeName}`;
  await RNFS.writeFile(path, base64, 'base64');
  await FileViewer.open(path, {showOpenWithDialog: true});
}
