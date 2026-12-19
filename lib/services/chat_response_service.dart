import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../services/attachment_service.dart';
import '../services/max_api.dart';

class ChatResponse {
  const ChatResponse({
    required this.text,
    required this.provider,
    this.artifactBytes,
    this.artifactMime,
    this.artifactName,
    this.confirmations = const [],
    this.connectionRequests = const [],
    this.attachmentIds = const [],
  });

  final String text;
  final String provider;
  final Uint8List? artifactBytes;
  final String? artifactMime;
  final String? artifactName;
  final List<Map<String, dynamic>> confirmations;
  final List<Map<String, dynamic>> connectionRequests;
  final List<String> attachmentIds;
}

/// Coordinates the supported response paths without mixing transport logic
/// into the chat screen's widget/state lifecycle.
class ChatResponseService {
  ChatResponseService({required MaxApi api}) : _api = api;

  final MaxApi _api;

  String normalizeReply(dynamic value) => _normalizeReply(value);

  Future<ChatResponse> send({
    required String conversationId,
    required String prompt,
    required List<PlatformFile> attachments,
    required List<Map<String, dynamic>> history,
    void Function(String text)? onTextUpdate,
    void Function(Map<String, dynamic> metadata)? onMetadata,
    bool persistAttachments = true,
    bool codingMode = false,
  }) async {
    final prepared = attachments.isEmpty
        ? null
        : await MaxAttachmentService.prepare(attachments);
    final contextualPrompt = prepared != null && prepared.fileContext.isNotEmpty
        ? '$prompt\n\n[Attached files supplied by the user]\n${prepared.fileContext}'
        : prompt;
    final boundedPrompt = contextualPrompt.length > 10000
        ? contextualPrompt.substring(0, 10000)
        : contextualPrompt;

    if (_isImageGenerationRequest(prompt)) {
      final result = await _api.generateImage(prompt);
      final bytes = _decodeArtifact(result, 'MAX returned no image data.');
      return ChatResponse(
        text: "Here's the image I created for you.",
        provider: 'image-generator',
        artifactBytes: bytes,
        artifactMime: (result['mime'] ?? 'image/png').toString(),
        artifactName:
            (result['filename'] ?? 'max-generated-image.png').toString(),
      );
    }

    if (_isFileGenerationRequest(prompt)) {
      final result = await _api.generateFile(prompt);
      final bytes = _decodeArtifact(
        result,
        'MAX returned no downloadable file data.',
      );
      final filename =
          (result['filename'] ?? 'max-generated-file').toString();
      return ChatResponse(
        text: "I've created **$filename**. Preview or save it below.",
        provider: 'file-generator',
        artifactBytes: bytes,
        artifactMime: (result['mime'] ?? 'application/octet-stream').toString(),
        artifactName: filename,
      );
    }

    if (prepared != null && prepared.images.isNotEmpty) {
      final uploadedAttachmentIds = <String>[];
      try {
        if (persistAttachments) {
          for (final file in attachments) {
            final extension = (file.extension ?? file.name.split('.').last).toLowerCase();
            final mimeType = switch (extension) {
              'jpg' || 'jpeg' => 'image/jpeg',
              'png' => 'image/png',
              'webp' => 'image/webp',
              _ => null,
            };
            if (mimeType == null || file.bytes == null) continue;

            final uploaded = await _api.uploadImageAttachment(
              conversationId: conversationId,
              filename: file.name,
              mimeType: mimeType,
              bytes: file.bytes!,
            );
            final id = uploaded['id']?.toString() ?? '';
            if (id.isNotEmpty) uploadedAttachmentIds.add(id);
          }
        }

        final result = await _api.visionReply(
          prompt,
          prepared.images,
          prepared.fileContext,
          history: history
              .map((message) => {
                    'role': message['role']?.toString() ?? 'user',
                    'content': message['content']?.toString() ?? '',
                  })
              .toList(),
        );
        return ChatResponse(
          text: _normalizeReply(
            result['reply'] ?? result['message'] ?? result['output'],
          ),
          provider: 'groq-vision',
          attachmentIds: uploadedAttachmentIds,
        );
      } catch (_) {
        for (final id in uploadedAttachmentIds) {
          try {
            await _api.deleteImageAttachment(conversationId, id);
          } catch (_) {
            // Keep the original failure; backend cleanup can be retried later.
          }
        }
        rethrow;
      }
    }

    final streamedText = StringBuffer();
    var confirmations = <Map<String, dynamic>>[];
    var connectionRequests = <Map<String, dynamic>>[];

    await for (final delta in _api.sendMessage(
      conversationId,
      boundedPrompt,
      codingMode: codingMode,
      onCompleted: (metadata) {
        final rawConfirmations = metadata['confirmations'];
        if (rawConfirmations is List) {
          confirmations = rawConfirmations
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
        final rawConnections = metadata['connections'];
        if (rawConnections is List) {
          connectionRequests = rawConnections
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
        onMetadata?.call(metadata);
      },
    )) {
      streamedText.write(delta);
      onTextUpdate?.call(streamedText.toString());
    }

    return ChatResponse(
      text: streamedText.toString(),
      provider: 'max-orchestrator',
      confirmations: confirmations,
      connectionRequests: connectionRequests,
    );
  }

  Uint8List _decodeArtifact(
    Map<String, dynamic> result,
    String emptyMessage,
  ) {
    final encoded = result['base64']?.toString() ?? '';
    if (encoded.isEmpty) throw Exception(emptyMessage);
    try {
      return base64Decode(encoded);
    } on FormatException {
      throw Exception('MAX returned an invalid generated file.');
    }
  }

  bool _isImageGenerationRequest(String value) {
    final action = RegExp(
      r'\b(generate|create|make|draw|design|illustrate|render)\b',
      caseSensitive: false,
    );
    final subject = RegExp(
      r'\b(image|picture|photo|illustration|artwork|wallpaper|logo|poster|thumbnail|visual)\b',
      caseSensitive: false,
    );
    return action.hasMatch(value) && subject.hasMatch(value);
  }

  bool _isFileGenerationRequest(String value) {
    final action = RegExp(
      r'\b(create|make|generate|build|package|export|write)\b',
      caseSensitive: false,
    );
    final subject = RegExp(
      r'\b(file|files|pdf|docx|word document|xlsx|excel|spreadsheet|csv|html file|json file|text file)\b',
      caseSensitive: false,
    );
    return action.hasMatch(value) && subject.hasMatch(value);
  }

  String _normalizeReply(dynamic value, [int depth = 0]) {
    if (value == null || depth > 5) return '';
    if (value is String) return value.trim();
    if (value is List) {
      return value
          .map((item) => _normalizeReply(item, depth + 1))
          .where((text) => text.isNotEmpty)
          .join('\n\n');
    }
    if (value is Map) {
      for (final key in [
        'text',
        'markdown',
        'content',
        'message',
        'output',
        'value',
        'payload',
        'data',
        'messages',
        'items',
      ]) {
        if (value[key] != null) {
          final text = _normalizeReply(value[key], depth + 1);
          if (text.isNotEmpty) return text;
        }
      }
    }
    return '';
  }
}
