import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:max_ai/config/app_config.dart';
import 'package:max_ai/models/chat_message.dart';
import 'package:max_ai/services/auth_service.dart';
import 'package:max_ai/services/chat_response_service.dart';
import 'package:max_ai/services/max_api.dart';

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

  group('MAX Voice synthesis', () {
    test('uses the authenticated MAX Backend speech endpoint and accepts WAV', () async {
      late http.Request captured;
      final api = MaxApi(
        client: MockClient((request) async {
          captured = request;
          return http.Response.bytes(
            Uint8List.fromList([82, 73, 70, 70, 0, 0, 0, 0, 87, 65, 86, 69]),
            200,
            headers: {'content-type': 'audio/wav; charset=binary'},
          );
        }),
        accessTokenProvider: () async => 'native-access-token',
      );

      final audio = await api.synthesizeSpeech('Hello MAX', voiceSlot: '1');

      expect(captured.url.toString(), 'https://ai.max-ai.name.ng/api/v1/voice/speak');
      expect(captured.headers['Authorization'], 'Bearer native-access-token');
      expect(captured.headers['Accept'], contains('audio/wav'));
      expect(jsonDecode(captured.body), {
        'text': 'Hello MAX',
        'voiceSlot': '1',
      });
      expect(audio.contentType, 'audio/wav');
      expect(audio.bytes.take(4), [82, 73, 70, 70]);
      api.dispose();
    });

    test('refreshes an expired access token once before retrying speech', () async {
      final authorizationHeaders = <String>[];
      var refreshCalls = 0;
      var requests = 0;
      final api = MaxApi(
        client: MockClient((request) async {
          requests += 1;
          authorizationHeaders.add(request.headers['Authorization'] ?? '');
          if (requests == 1) {
            return http.Response(
              jsonEncode({'error': {'message': 'Expired access token'}}),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response.bytes(
            Uint8List.fromList([1, 2, 3, 4]),
            200,
            headers: {'content-type': 'audio/mpeg'},
          );
        }),
        accessTokenProvider: () async => 'expired-token',
        refreshAccessToken: (rejectedToken) async {
          expect(rejectedToken, 'expired-token');
          refreshCalls += 1;
          return 'refreshed-token';
        },
      );

      final audio = await api.synthesizeSpeech('Speak again');

      expect(requests, 2);
      expect(refreshCalls, 1);
      expect(authorizationHeaders, [
        'Bearer expired-token',
        'Bearer refreshed-token',
      ]);
      expect(audio.contentType, 'audio/mpeg');
      api.dispose();
    });

    test('rejects non-audio responses instead of trying to play an error page', () async {
      final api = MaxApi(
        client: MockClient((request) async => http.Response(
          '<html>service unavailable</html>',
          200,
          headers: {'content-type': 'text/html'},
        )),
        accessTokenProvider: () async => 'native-access-token',
      );

      await expectLater(
        api.synthesizeSpeech('Hello MAX'),
        throwsA(isA<MaxApiException>()),
      );
      api.dispose();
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
}
