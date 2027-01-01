import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'auth_service.dart';

class MaxApiException implements Exception {
  const MaxApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Authenticated API boundary for MAX Backend, MAX Auth and MAX web routes.
///
/// UI code should call named methods here rather than constructing endpoints
/// or authorization headers itself.
class MaxApi {
  MaxApi({MaxAuthService? auth}) : _auth = auth ?? MaxAuthService.instance;

  final MaxAuthService _auth;
  final http.Client _client = http.Client();

  Map<String, String> _headers(
    String accessToken, {
    bool includeWebOrigin = false,
  }) {
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
      if (includeWebOrigin) 'Origin': AppConfig.webBase,
    };
  }

  dynamic _decode(http.Response response) {
    dynamic payload;
    if (response.bodyBytes.isEmpty) {
      payload = <String, dynamic>{};
    } else {
      try {
        payload = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        payload = <String, dynamic>{};
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = payload is Map
          ? ((payload['error'] is Map
                  ? payload['error']['message']
                  : payload['error']) ??
              payload['message'])
          : null;
      throw MaxApiException(
        message?.toString() ??
            'MAX request failed (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (payload is Map && payload.containsKey('data')) {
      return payload['data'];
    }
    return payload;
  }

  Map<String, dynamic> _asMap(dynamic value, String operation) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw MaxApiException('MAX returned an invalid response for $operation.');
  }

  List<Map<String, dynamic>> _asMapList(dynamic value, String key) {
    final list = value is List
        ? value
        : value is Map && value[key] is List
            ? value[key] as List
            : const <dynamic>[];
    return list
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<dynamic> _request(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    bool includeWebOrigin = false,
  }) async {
    Future<http.Response> send(String accessToken) async {
      final request = http.Request(method, uri)
        ..headers.addAll(_headers(
          accessToken,
          includeWebOrigin: includeWebOrigin,
        ));
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      return http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 45));
    }

    var token = await _auth.requireAccessToken();
    var response = await send(token);
    if (response.statusCode == 401) {
      token = await _auth.refreshAfterUnauthorized(token);
      response = await send(token);
    }
    return _decode(response);
  }

  Future<Map<String, dynamic>> visionReply(
    String message,
    List<Map<String, String>> images,
    String fileContext, {
    List<Map<String, String>> history = const [],
  }) async {
    final result = await _request(
      'POST',
      AppConfig.webApiUri('/api/vision-chat'),
      includeWebOrigin: true,
      body: {
        'message': message,
        'images': images,
        'fileContext': fileContext,
        'history': history,
      },
    );
    return _asMap(result, 'vision response');
  }

  Future<List<Map<String, dynamic>>> conversations() async {
    final result = await _request(
      'GET',
      AppConfig.backendUri('conversations'),
    );
    return _asMapList(result, 'conversations');
  }

  Future<Map<String, dynamic>> createConversation() async {
    final result = await _request(
      'POST',
      AppConfig.backendUri('conversations'),
      body: {'title': 'New chat'},
    );
    return _asMap(result, 'new conversation');
  }

  Future<Map<String, dynamic>> conversation(String id) async {
    final result = await _request(
      'GET',
      AppConfig.backendUri('conversations/${Uri.encodeComponent(id)}'),
    );
    return _asMap(result, 'conversation');
  }


  Future<Map<String, dynamic>> renameConversation(
    String id,
    String title,
  ) async {
    final result = await _request(
      'PATCH',
      AppConfig.backendUri('conversations/${Uri.encodeComponent(id)}'),
      body: {'title': title},
    );
    return _asMap(result, 'renamed conversation');
  }

  Future<void> deleteConversation(String id) async {
    await _request(
      'DELETE',
      AppConfig.backendUri('conversations/${Uri.encodeComponent(id)}'),
    );
  }

  Stream<String> sendMessage(
    String conversationId,
    String content, {
    bool codingMode = false,
    void Function(Map<String, dynamic>)? onCompleted,
  }) async* {
    final streamUri = AppConfig.backendUri(
      'conversations/${Uri.encodeComponent(conversationId)}/messages/stream',
    );

    Future<http.StreamedResponse> sendStream(String accessToken) async {
      final request = http.Request('POST', streamUri);
      request.headers.addAll(_headers(accessToken));
      request.headers['Accept'] = 'text/event-stream';
      request.body = jsonEncode({
        'content': content,
        if (codingMode) 'codingMode': true,
      });
      return _client.send(request).timeout(const Duration(seconds: 30));
    }

    var token = await _auth.requireAccessToken();
    var response = await sendStream(token);
    if (response.statusCode == 401) {
      await response.stream.drain<void>();
      token = await _auth.refreshAfterUnauthorized(token);
      response = await sendStream(token);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final raw = await response.stream.bytesToString();
      dynamic payload;
      try {
        payload = jsonDecode(raw);
      } on FormatException {
        payload = null;
      }
      final message = payload is Map
          ? ((payload['error'] is Map
                  ? payload['error']['message']
                  : payload['error']) ??
              payload['message'])
          : null;
      throw MaxApiException(
        message?.toString() ??
            'MAX could not send this message (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    await for (final event in _parseSse(response.stream)) {
      if (event.name == 'text_delta') {
        dynamic payload;
        try {
          payload = jsonDecode(event.data);
        } on FormatException {
          payload = event.data;
        }

        if (payload is String && payload.isNotEmpty) {
          yield payload;
        } else if (payload is Map && payload['text'] is String) {
          yield payload['text'] as String;
        }
      } else if (event.name == 'response_completed') {
        dynamic payload;
        try {
          payload = jsonDecode(event.data);
        } on FormatException {
          payload = null;
        }
        if (payload is Map) {
          onCompleted?.call(Map<String, dynamic>.from(payload));
        }
      } else if (event.name == 'response_error') {
        dynamic payload;
        try {
          payload = jsonDecode(event.data);
        } on FormatException {
          payload = null;
        }
        final message = payload is Map
            ? payload['message']?.toString()
            : null;
        throw MaxApiException(message ?? 'MAX response failed.');
      }
    }
  }

  Stream<_SseEvent> _parseSse(Stream<List<int>> source) async* {
    var eventName = 'message';
    final dataLines = <String>[];

    await for (final line
        in source.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (dataLines.isNotEmpty) {
          yield _SseEvent(eventName, dataLines.join('\n'));
        }
        eventName = 'message';
        dataLines.clear();
        continue;
      }

      if (line.startsWith(':')) continue;
      if (line.startsWith('event:')) {
        eventName = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        var data = line.substring(5);
        if (data.startsWith(' ')) data = data.substring(1);
        dataLines.add(data);
      }
    }

    if (dataLines.isNotEmpty) {
      yield _SseEvent(eventName, dataLines.join('\n'));
    }
  }

  /// Starts an anonymous MAX guest session (`POST /guest/sessions`).
  Future<Map<String, dynamic>> createGuestSession() async {
    final response = await _client
        .post(
          AppConfig.backendUri('guest/sessions'),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 20));
    return _asMap(_decode(response), 'guest session');
  }

  /// Sends one guest turn straight to MAX Backend (`POST /guest/messages`).
  /// [turns] use the roles `user` and `model`, newest last.
  Future<String> sendGuestMessage(
    String sessionToken,
    List<Map<String, String>> turns,
  ) async {
    if (turns.isEmpty || turns.last['role'] != 'user') {
      throw MaxApiException(
        'MAX could not prepare this guest message. Please try again.',
      );
    }
    final response = await _client
        .post(
          AppConfig.backendUri('guest/messages'),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'X-MAX-Guest-Session': sessionToken,
          },
          body: jsonEncode({
            'latestContent': turns.last['content'],
            'messages': turns,
          }),
        )
        .timeout(const Duration(seconds: 90));
    final data = _asMap(_decode(response), 'guest reply');
    final message = data['message'];
    final text = message is Map ? (message['content'] ?? '').toString() : '';
    if (text.trim().isEmpty) {
      throw MaxApiException('MAX returned an empty guest response.');
    }
    return text;
  }

  /// Whether this MAX account may use Max Code. Mirrors max-code-mode.js:
  /// `maxOneIncluded` or an active/cancelling/past-due Max Code subscription.
  /// Any failure means "not verified", so Max Code stays locked.
  Future<bool> hasMaxCodeAccess() async {
    Future<http.Response> fetch(String token) => _client.get(
          AppConfig.authApiUri('subscriptions/max-code/catalog'),
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 20));

    var token = await _auth.requireAccessToken();
    var response = await fetch(token);
    if (response.statusCode == 401) {
      token = await _auth.refreshAfterUnauthorized(token);
      response = await fetch(token);
    }
    final data = _asMap(_decode(response), 'Max Code catalog');
    final subscription = data['activeSubscription'];
    final status = subscription is Map
        ? (subscription['status'] ?? '').toString().toUpperCase()
        : '';
    return data['maxOneIncluded'] == true ||
        const ['ACTIVE', 'CANCEL_AT_PERIOD_END', 'PAST_DUE'].contains(status);
  }

  /// School memberships of the signed-in MAX account (`GET /schools`).
  Future<List<Map<String, dynamic>>> schoolMemberships() async {
    final data = await _request('GET', AppConfig.backendUri('schools'));
    return _asMapList(data, 'memberships');
  }

  /// Verified school context for one school (`GET /schools/:id`).
  Future<Map<String, dynamic>> schoolContext(String schoolId) async {
    final data = await _request(
      'GET',
      AppConfig.backendUri('schools/${Uri.encodeComponent(schoolId)}'),
    );
    return _asMap(data, 'school context');
  }

  Future<List<Map<String, dynamic>>> schoolAnnouncements(String schoolId) async {
    final data = await _request(
      'GET',
      AppConfig.backendUri('schools/${Uri.encodeComponent(schoolId)}/announcements'),
    );
    return _asMapList(data, 'announcements');
  }

  Future<List<Map<String, dynamic>>> schoolAssignments(String schoolId) async {
    final data = await _request(
      'GET',
      AppConfig.backendUri('schools/${Uri.encodeComponent(schoolId)}/assignments'),
    );
    return _asMapList(data, 'assignments');
  }

  Future<List<Map<String, dynamic>>> schoolTimetable(String schoolId) async {
    final data = await _request(
      'GET',
      AppConfig.backendUri('schools/${Uri.encodeComponent(schoolId)}/timetable'),
    );
    return _asMapList(data, 'timetable');
  }

  Future<Map<String, dynamic>> executeConfirmedAction(String id) async {
    final encodedId = Uri.encodeComponent(id);
    await _request(
      'POST',
      AppConfig.backendUri('confirmations/$encodedId/confirm'),
      body: const <String, dynamic>{},
    );
    final result = await _request(
      'POST',
      AppConfig.backendUri('confirmations/$encodedId/execute'),
      body: const <String, dynamic>{},
    );
    return _asMap(result, 'confirmed action');
  }

  Future<void> cancelConfirmation(String id) async {
    await _request(
      'POST',
      AppConfig.backendUri(
        'confirmations/${Uri.encodeComponent(id)}/cancel',
      ),
      body: const <String, dynamic>{},
    );
  }

  Future<Map<String, dynamic>> generateFile(String prompt) async {
    final result = await _request(
      'POST',
      AppConfig.webApiUri('/api/create-file'),
      includeWebOrigin: true,
      body: {'prompt': prompt},
    );
    return _asMap(result, 'generated file');
  }

  Future<Map<String, dynamic>> generateImage(String prompt) async {
    final result = await _request(
      'POST',
      AppConfig.webApiUri('/api/generate-image'),
      includeWebOrigin: true,
      body: {'prompt': prompt},
    );
    return _asMap(result, 'generated image');
  }


  Future<Map<String, dynamic>> uploadImageAttachment({
    required String conversationId,
    required String filename,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      throw const MaxApiException('Images must be between 1 byte and 10 MB.');
    }

    final encodedConversationId = Uri.encodeComponent(conversationId);
    final signed = _asMap(
      await _request(
        'POST',
        AppConfig.backendUri(
          'conversations/$encodedConversationId/attachments/sign',
        ),
        body: {
          'filename': filename,
          'mimeType': mimeType,
          'sizeBytes': bytes.length,
        },
      ),
      'image upload signature',
    );

    final cloudName = signed['cloudName']?.toString() ?? '';
    final apiKey = signed['apiKey']?.toString() ?? '';
    final timestamp = signed['timestamp']?.toString() ?? '';
    final signature = signed['signature']?.toString() ?? '';
    final publicId = signed['publicId']?.toString() ?? '';
    final uploadType = signed['type']?.toString() ?? 'authenticated';
    final attachmentId = signed['attachmentId']?.toString() ?? '';

    if ([cloudName, apiKey, timestamp, signature, publicId, attachmentId]
        .any((value) => value.isEmpty)) {
      throw const MaxApiException('MAX returned an incomplete image upload signature.');
    }

    final uploadUri = Uri.https(
      'api.cloudinary.com',
      '/v1_1/$cloudName/image/upload',
    );
    final uploadRequest = http.MultipartRequest('POST', uploadUri)
      ..fields.addAll({
        'api_key': apiKey,
        'timestamp': timestamp,
        'signature': signature,
        'public_id': publicId,
        'type': uploadType,
      })
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
        ),
      );

    final streamed = await _client
        .send(uploadRequest)
        .timeout(const Duration(seconds: 45));
    final uploadResponse = await http.Response.fromStream(streamed)
        .timeout(const Duration(seconds: 45));
    final cloudinary = _asMap(
      _decode(uploadResponse),
      'Cloudinary image upload',
    );

    final uploadedPublicId = cloudinary['public_id']?.toString() ?? '';
    final version = int.tryParse(cloudinary['version']?.toString() ?? '');
    final uploadSignature = cloudinary['signature']?.toString() ?? '';
    if (uploadedPublicId != publicId || version == null || uploadSignature.isEmpty) {
      throw const MaxApiException('Cloudinary returned incomplete image metadata.');
    }

    final completed = await _request(
      'POST',
      AppConfig.backendUri(
        'conversations/$encodedConversationId/attachments/complete',
      ),
      body: {
        'attachmentId': attachmentId,
        'filename': filename,
        'publicId': uploadedPublicId,
        'version': version,
        'signature': uploadSignature,
      },
    );
    return _asMap(completed, 'completed image attachment');
  }

  Future<void> deleteImageAttachment(
    String conversationId,
    String attachmentId,
  ) async {
    await _request(
      'DELETE',
      AppConfig.backendUri(
        'conversations/${Uri.encodeComponent(conversationId)}/attachments/${Uri.encodeComponent(attachmentId)}',
      ),
    );
  }

  Future<void> recordMessages(
    String conversationId,
    List<Map<String, dynamic>> messages,
  ) async {
    await _request(
      'POST',
      AppConfig.backendUri(
        'conversations/${Uri.encodeComponent(conversationId)}/messages/record',
      ),
      body: {'messages': messages},
    );
  }

  Future<List<Map<String, dynamic>>> memories() async {
    final result = await _request(
      'GET',
      AppConfig.backendUri('memories'),
    );
    return _asMapList(result, 'memories');
  }

  Future<dynamic> homeRequest(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) {
    return _request(
      'POST',
      AppConfig.webApiUri('/api/home'),
      includeWebOrigin: true,
      body: {
        'path': path,
        'method': method,
        if (body != null) 'body': body,
      },
    );
  }

  Future<List<Map<String, dynamic>>> connectedAccounts() async {
    final result = await _request(
      'GET',
      AppConfig.authApiUri('/oauth/connected-apps'),
    );
    if (result is Map) {
      for (final key in ['accounts', 'connectedApps', 'apps']) {
        if (result[key] is List) return _asMapList(result[key], key);
      }
    }
    return _asMapList(result, 'accounts');
  }

  Future<Map<String, dynamic>> profile() async {
    final result = await _request('GET', AppConfig.authApiUri('/profile'));
    return _asMap(result, 'MAX Auth profile');
  }

  Future<Map<String, dynamic>> aiProfile() async {
    final result = await _request('GET', AppConfig.authApiUri('/profile/ai'));
    return _asMap(result, 'MAX AI personalization profile');
  }

  void dispose() => _client.close();
}

/// A single Server-Sent Event decoded from the MAX streaming response.
class _SseEvent {
  const _SseEvent(this.name, this.data);

  final String name;
  final String data;
}
