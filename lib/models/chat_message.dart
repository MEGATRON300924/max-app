import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// One message row in a MAX conversation, including UI-only response metadata.
class ChatMessage {
  ChatMessage(
    this.role,
    this.text, {
    this.id,
    this.attachments = const [],
    this.confirmations = const [],
    this.connectionRequests = const [],
    this.showDuration = false,
  });

  final String role;
  final String? id;
  final List<PlatformFile> attachments;
  List<Map<String, dynamic>> confirmations;
  List<Map<String, dynamic>> connectionRequests;
  final bool showDuration;

  String text;
  int? elapsedSeconds;
  Uint8List? artifactBytes;
  String? artifactMime;
  String? artifactName;

  bool get isUser => role == 'user';
  bool get hasArtifact => artifactBytes != null;
}
