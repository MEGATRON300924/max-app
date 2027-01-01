import {launchCamera, launchImageLibrary, type Asset} from 'react-native-image-picker';
import {maxApi} from './maxApi';
import type {ChatAttachment} from '../types/chat';

export type PickedImage = {
  uri: string;
  name: string;
  type: string;
  sizeBytes: number;
  base64: string;
};

const MAX_IMAGE_BYTES = 10 * 1024 * 1024;
const ALLOWED_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp', 'image/gif']);

export async function pickChatImages(dataSaver = false): Promise<PickedImage[]> {
  const result = await launchImageLibrary({
    mediaType: 'photo',
    selectionLimit: 3,
    includeBase64: true,
    quality: dataSaver ? 0.45 : 0.7,
    maxWidth: dataSaver ? 960 : 1440,
    maxHeight: dataSaver ? 960 : 1440,
  });
  if (result.didCancel) return [];
  if (result.errorCode) throw new Error(result.errorMessage || 'Could not open your photo library.');
  return (result.assets || []).map((asset: Asset) => {
    const type = asset.type || 'image/jpeg';
    const sizeBytes = asset.fileSize || 0;
    if (!asset.uri) throw new Error('The selected image has no readable file URI.');
    if (!asset.base64) throw new Error('MAX could not prepare this image for analysis. Please choose another image.');
    if (!ALLOWED_TYPES.has(type)) throw new Error('MAX currently supports JPEG, PNG, WebP and GIF images.');
    if (sizeBytes <= 0 || sizeBytes > MAX_IMAGE_BYTES) throw new Error('Each image must be smaller than 10 MB.');
    return {
      uri: asset.uri,
      name: asset.fileName || `max-image-${Date.now()}.jpg`,
      type,
      sizeBytes,
      base64: asset.base64,
    };
  });
}


export async function takeChatPhoto(dataSaver = false): Promise<PickedImage[]> {
  const result = await launchCamera({
    mediaType: 'photo',
    includeBase64: true,
    saveToPhotos: false,
    quality: dataSaver ? 0.45 : 0.7,
    maxWidth: dataSaver ? 960 : 1440,
    maxHeight: dataSaver ? 960 : 1440,
  });
  if (result.didCancel) return [];
  if (result.errorCode) throw new Error(result.errorMessage || 'Could not open your camera.');
  return (result.assets || []).map((asset: Asset) => {
    const type = asset.type || 'image/jpeg';
    const sizeBytes = asset.fileSize || 0;
    if (!asset.uri || !asset.base64) throw new Error('MAX could not prepare this photo for analysis.');
    if (!ALLOWED_TYPES.has(type)) throw new Error('MAX currently supports JPEG, PNG, WebP and GIF images.');
    if (sizeBytes <= 0 || sizeBytes > MAX_IMAGE_BYTES) throw new Error('The photo must be smaller than 10 MB.');
    return {uri: asset.uri, name: asset.fileName || `max-camera-${Date.now()}.jpg`, type, sizeBytes, base64: asset.base64};
  });
}

export async function uploadChatImage(conversationId: string, file: PickedImage): Promise<ChatAttachment> {
  const signed = await maxApi.signChatImageUpload(conversationId, {
    filename: file.name,
    mimeType: file.type,
    sizeBytes: file.sizeBytes,
  });

  const form = new FormData();
  form.append('file', {
    uri: file.uri,
    type: file.type,
    name: file.name,
  } as unknown as Blob);
  form.append('api_key', signed.apiKey);
  form.append('timestamp', String(signed.timestamp));
  form.append('signature', signed.signature);
  form.append('public_id', signed.publicId);
  form.append('type', signed.type);

  const response = await fetch(
    `https://api.cloudinary.com/v1_1/${encodeURIComponent(signed.cloudName)}/image/upload`,
    {method: 'POST', body: form},
  );
  const uploaded = await response.json().catch(() => ({})) as Record<string, unknown>;
  if (!response.ok || typeof uploaded.public_id !== 'string'
      || typeof uploaded.signature !== 'string' || typeof uploaded.version !== 'number') {
    const error = uploaded.error && typeof uploaded.error === 'object'
      ? (uploaded.error as Record<string, unknown>).message : undefined;
    throw new Error(typeof error === 'string' ? error : `Could not upload ${file.name}.`);
  }

  return maxApi.completeChatImageUpload(conversationId, {
    attachmentId: signed.attachmentId,
    filename: file.name,
    publicId: uploaded.public_id,
    version: uploaded.version,
    signature: uploaded.signature,
  });
}
