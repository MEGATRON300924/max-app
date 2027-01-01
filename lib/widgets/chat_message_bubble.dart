import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/chat_message.dart';
import '../screens/artifact_screen.dart';

typedef ChatMessageAction = Future<void> Function(
  ChatMessage message,
  Map<String, dynamic> action,
);

typedef ChatConnectionAction = Future<void> Function(
  ChatMessage message,
  Map<String, dynamic> request,
);

class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isCurrentTask,
    required this.isSending,
    required this.typingIndicator,
    required this.onOpenConnection,
    required this.onVerifyConnection,
    required this.onDismissConnection,
    required this.onRunConfirmation,
    required this.onCancelConfirmation,
  });

  final ChatMessage message;
  final bool isCurrentTask;
  final bool isSending;
  final Widget typingIndicator;
  final Future<void> Function(Map<String, dynamic>) onOpenConnection;
  final ChatConnectionAction onVerifyConnection;
  final void Function(ChatMessage, Map<String, dynamic>) onDismissConnection;
  final ChatMessageAction onRunConfirmation;
  final ChatMessageAction onCancelConfirmation;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final videoPreview = _youtubePreviewCard(message.text);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * (isUser ? .84 : .97),
          ),
          margin: const EdgeInsets.only(bottom: 16),
          padding: EdgeInsets.symmetric(
            horizontal: isUser ? 15 : 2,
            vertical: isUser ? 11 : 2,
          ),
          decoration: BoxDecoration(
            color: isUser ? const Color(0xFF151515) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: isUser ? Border.all(color: const Color(0xFF2C2C2C)) : null,
          ),
          child: isUser ? _userMessage(context) : _assistantMessage(context, videoPreview),
        ),
      ),
    );
  }

  Widget _userMessage(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message.text, style: const TextStyle(fontSize: 15, height: 1.45)),
        if (message.attachments.isNotEmpty || message.remoteAttachments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                ...message.attachments.map(_attachmentPreview),
                ...message.remoteAttachments.map(_remoteAttachmentPreview),
              ],
            ),
          ),
      ],
    );
  }

  Widget _remoteAttachmentPreview(ChatAttachment file) {
    if (file.isImage && file.url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          file.url,
          width: 132,
          height: 104,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            width: 132,
            height: 104,
            color: Colors.white10,
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image_outlined, color: Colors.white38),
          ),
        ),
      );
    }

    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text(file.name, style: const TextStyle(fontSize: 10)),
      avatar: Icon(
        file.type.contains('pdf') ? Icons.picture_as_pdf : Icons.attach_file,
        size: 13,
      ),
    );
  }

  Widget _attachmentPreview(PlatformFile file) {
    final extension = (file.extension ?? file.name.split('.').last).toLowerCase();
    final isImage = ['jpg', 'jpeg', 'png', 'webp'].contains(extension);

    if (isImage && file.bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          file.bytes!,
          width: 132,
          height: 104,
          fit: BoxFit.cover,
        ),
      );
    }

    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text(file.name, style: const TextStyle(fontSize: 10)),
      avatar: Icon(
        extension == 'pdf' ? Icons.picture_as_pdf : Icons.attach_file,
        size: 13,
      ),
    );
  }

  Widget _assistantMessage(BuildContext context, Widget? videoPreview) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.text.isEmpty && isCurrentTask)
          typingIndicator
        else if (message.text.isNotEmpty)
          MarkdownBody(
            data: message.text,
            selectable: true,
            styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
              p: const TextStyle(
                fontSize: 15,
                height: 1.55,
                color: Color(0xFFE5E7EB),
              ),
              codeblockDecoration: BoxDecoration(
                color: const Color(0xFF141414),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        if (isCurrentTask && message.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: typingIndicator,
          ),
        if (message.showDuration && message.elapsedSeconds != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Worked for ${(message.elapsedSeconds! ~/ 60).toString().padLeft(2, '0')}:${(message.elapsedSeconds! % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ),
        if (videoPreview != null) videoPreview,
        if (message.hasArtifact) _artifactCard(context),
        ...message.confirmations.map(_confirmationCard),
        ...message.connectionRequests.map(_connectionCard),
      ],
    );
  }

  Widget _connectionCard(Map<String, dynamic> request) {
    final provider = (request['provider'] ?? 'service').toString();
    final label = provider == 'github' ? 'GitHub' : provider;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF3B82F6).withOpacity(.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Connect $label to MAX AI',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(
            'To complete your request, connect your $label account through MAX Auth.',
            style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => onOpenConnection(request),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                  ),
                  child: const Text('Yes, connect'),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => onDismissConnection(message, request),
                  child: const Text('No'),
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: () => onVerifyConnection(message, request),
            child: const Text('Continue in MAX Chat'),
          ),
        ],
      ),
    );
  }

  Widget _confirmationCard(Map<String, dynamic> action) {
    final summary =
        (action['confirmationSummary'] ?? 'Allow MAX to perform this action?')
            .toString();

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF3B82F6).withOpacity(.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 17, color: Color(0xFF93C5FD)),
              SizedBox(width: 8),
              Text(
                'Confirmation required',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(summary, style: const TextStyle(fontSize: 13, height: 1.4)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: isSending
                      ? null
                      : () => onRunConfirmation(message, action),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                  ),
                  child: const Text('Confirm & run'),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: isSending
                    ? null
                    : () => onCancelConfirmation(message, action),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _artifactCard(BuildContext context) {
    final bytes = message.artifactBytes!;
    final mime = message.artifactMime ?? 'application/octet-stream';
    final filename = message.artifactName ?? 'max-file';
    final isImage = mime.startsWith('image/');

    void openArtifact() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ArtifactScreen(
            bytes: bytes,
            mime: mime,
            filename: filename,
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF303038)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.memory(bytes, width: 260, fit: BoxFit.contain),
            ),
          if (!isImage)
            Row(
              children: [
                Icon(
                  mime.contains('pdf')
                      ? Icons.picture_as_pdf
                      : Icons.insert_drive_file,
                  color: const Color(0xFF60A5FA),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    filename,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: openArtifact,
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Preview'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: openArtifact,
                tooltip: 'Save or share',
                icon: const Icon(Icons.download_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget? _youtubePreviewCard(String text) {
    final id = _youtubeVideoId(text);
    if (id == null) return null;

    final titleMatch = RegExp(
      r'\[([^\]]+)\]\((?:https?://)?(?:www\.)?(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/shorts/)[A-Za-z0-9_-]{11}[^)]*\)',
    ).firstMatch(text);
    final title = titleMatch?.group(1) ?? 'Watch on YouTube';
    final url = Uri.parse('https://www.youtube.com/watch?v=$id');

    return InkWell(
      onTap: () => launchUrl(url, mode: LaunchMode.externalApplication),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                'https://img.youtube.com/vi/$id/hqdefault.jpg',
                width: 116,
                height: 66,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 116,
                  height: 66,
                  color: Colors.white10,
                  child: const Icon(
                    Icons.play_circle_outline,
                    color: Colors.white54,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'YouTube · Open video',
                    style: TextStyle(color: Colors.white54, fontSize: 10),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.play_circle_outline,
              color: Color(0xFF93C5FD),
              size: 26,
            ),
          ],
        ),
      ),
    );
  }

  String? _youtubeVideoId(String text) {
    final match = RegExp(
      r'(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/shorts/)([A-Za-z0-9_-]{11})',
    ).firstMatch(text);
    return match?.group(1);
  }
}
