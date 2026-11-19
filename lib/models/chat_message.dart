import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class ChatAttachment {
  const ChatAttachment({
    required this.id,
    required this.name,
    required this.type,
    required this.url,
    this.sizeBytes = 0,
  });

  final String id;
  final String name;
  final String type;
  final String url;
  final int sizeBytes;

  bool get isImage => type.toLowerCase().startsWith('image/');

  factory ChatAttachment.fromJson(Map<String, dynamic> json) {
    return ChatAttachment(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['originalName'] ?? 'Attachment').toString(),
      type: (json['type'] ?? json['mimeType'] ?? '').toString(),
      url: (json['url'] ?? json['secureUrl'] ?? '').toString(),
      sizeBytes: int.tryParse(
            (json['sizeBytes'] ?? json['size_bytes'] ?? 0).toString(),
          ) ??
          0,
    );
  }
}

/// One message row in a MAX conversation, including local and cloud attachments.
class ChatMessage {
  ChatMessage(
    this.role,
    this.text, {
    this.id,
    this.attachments = const [],
    this.remoteAttachments = const [],
    this.confirmations = const [],
    this.connectionRequests = const [],
    this.showDuration = false,
  });

  final String role;
  final String? id;
  final List<PlatformFile> attachments;
  final List<ChatAttachment> remoteAttachments;
  List<Map<String, dynamic>> confirmations;
  List<Map<String, dynamic>> connectionRequests;
  final bool showDuration;

  String text;
  int? elapsedSeconds;
  Uint8List? artifactBytes;
  String? artifactMime;
  String? artifactName;

  bool get isUser => role.toLowerCase() == 'user';
  bool get hasArtifact => artifactBytes != null;
}
