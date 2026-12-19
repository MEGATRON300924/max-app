import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:max_ai/config/app_config.dart';
import 'package:max_ai/models/chat_message.dart';
import 'package:max_ai/services/auth_service.dart';
import 'package:max_ai/services/chat_response_service.dart';
import 'package:max_ai/services/max_api.dart';
import 'package:max_ai/widgets/chat_welcome_view.dart';

void main() {
  group('Max AI application configuration', () {
    test('uses the dedicated native app identity', () {
      expect(AppConfig.appName, 'Max AI');
      expect(AppConfig.androidApplicationId, 'ng.name.maxai.max_chat');
      expect(AppConfig.redirectUri, 'ng.name.maxai.maxchat:/oauthredirect');
      expect(AppConfig.clientId, 'max_client_MK-upBUW5g5FTqiI');
    });

    test('joins service paths without duplicate slashes', () {
      expect(
        AppConfig.webApiUri('/api/vision-chat').toString(),
        'https://chat.max-ai.name.ng/api/vision-chat',
      );
      expect(
        AppConfig.authApiUri('/profile/ai').toString(),
        'https://auth.max-ai.name.ng/api/v1/profile/ai',
      );
      expect(
        AppConfig.backendUri('conversations').toString(),
        'https://ai.max-ai.name.ng/api/v1/conversations',
      );
    });

    test('requests only the scopes granted to the native client', () {
      expect(AppConfig.scopes, contains('offline_access'));
      expect(AppConfig.scopes, contains('profile:read'));
      expect(AppConfig.scopes, contains('memory:read'));
      expect(AppConfig.scopes, isNot(contains('profile:write')));
      expect(AppConfig.scopes, isNot(contains('memory:write')));
      expect(AppConfig.scopes, isNot(contains('connected-apps:read')));
    });
  });

  group('MAX account model', () {
    test('normalizes userinfo response fields', () {
      final user = MaxUser.fromJson({
        'sub': 'user-123',
        'name': 'MAX User',
        'email': 'user@example.com',
        'picture': 'https://example.com/avatar.png',
      });

      expect(user.id, 'user-123');
      expect(user.name, 'MAX User');
      expect(user.email, 'user@example.com');
      expect(user.picture, 'https://example.com/avatar.png');
      expect(user.betaTesterApproved, isFalse);
    });

    test('recognizes approved beta status variants', () {
      final user = MaxUser.fromJson({
        'user_id': 'user-456',
        'displayName': 'Beta User',
        'beta_tester_approved': true,
      });

      expect(user.id, 'user-456');
      expect(user.betaTesterApproved, isTrue);
    });
  });

  group('Chat response normalization', () {
    test('extracts readable text from nested MAX response payloads', () {
      final api = MaxApi();
      final service = ChatResponseService(api: api);

      expect(
        service.normalizeReply({
          'data': {
            'message': {
              'content': 'A normalized MAX response.',
            },
          },
        }),
        'A normalized MAX response.',
      );
      api.dispose();
    });
  });

  group('ChatMessage', () {
    test('parses saved cloud image attachments', () {
      final attachment = ChatAttachment.fromJson({
        'id': 'attachment-1',
        'name': 'diagram.png',
        'type': 'image/png',
        'url': 'https://res.cloudinary.com/example/image/authenticated/signed/v1/diagram.png',
        'sizeBytes': 512,
      });

      expect(attachment.isImage, isTrue);
      expect(attachment.name, 'diagram.png');
      expect(attachment.sizeBytes, 512);
    });

    test('recognises persisted uppercase user roles', () {
      final message = ChatMessage('USER', 'A saved message');
      expect(message.isUser, isTrue);
    });

    test('keeps message attachments and response metadata together', () {
      final attachment = PlatformFile(
        name: 'notes.txt',
        size: 4,
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      );
      final message = ChatMessage(
        'user',
        'Review this file',
        id: 'message-1',
        attachments: [attachment],
      );

      expect(message.isUser, isTrue);
      expect(message.hasArtifact, isFalse);
      expect(message.attachments.single.name, 'notes.txt');
    });
  });

  group('Welcome screen parity with the web chat', () {
    test('rotates the same six prompts as js/chat.js', () {
      expect(
        ChatWelcomeView.prompts.map((p) => p.label).toList(),
        [
          'surf the web',
          'manage your smart home',
          'code',
          'learn something new',
          'bring your ideas to life',
          'Play a song',
        ],
      );
    });
  });
}
