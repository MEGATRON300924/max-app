import 'dart:async';
import 'dart:convert';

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

class _SseEvent {
  const _SseEvent(this.name, this.data);

  final String name;
  final String data;
}

/// Authenticated API boundary for MAX Backend, MAX Auth and MAX web routes.
///
/// UI code should call named methods here rather than constructing endpoints
/// or authorization headers itself.
class MaxApi {
  MaxApi({MaxAuthService? auth}) : _auth = auth ?? MaxAuthService.instance;

  final MaxAuthService _auth;
  final http.Client _client = http.Client();

  Future<Map<String, String>> _headers({bool includeWebOrigin = false}) async {
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${await _auth.requireAccessToken()}',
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
    final request = http.Request(method, uri)
      ..headers.addAll(await _headers(includeWebOrigin: includeWebOrigin));
    if (body != null) request.body = jsonEncode(body);

    final streamed = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamed)
        .timeout(const Duration(seconds: 45));
    return _decode(response);
  }

  Future<Map<String, dynamic>> botpressReply(
    String message,
    String conversationId,
  ) async {
    final result = await _request(
      'POST',
      AppConfig.webApiUri('/api/botpress-chat'),
      includeWebOrigin: true,
      body: {'message': message, 'conversationId': conversationId},
    );
    return _asMap(result, 'Botpress response');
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
    void Function(Map<String, dynamic>)? onCompleted,
  }) async* {
    final request = http.Request(
      'POST',
      AppConfig.backendUri(
        'conversations/${Uri.encodeComponent(conversationId)}/messages/stream',
      ),
    );
    request.headers.addAll(await _headers());
    request.headers['Accept'] = 'text/event-stream';
    request.body = jsonEncode({'content': content});

    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));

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

  Future<void> deleteMemory(String id) async {
    await _request(
      'DELETE',
      AppConfig.backendUri('memories/${Uri.encodeComponent(id)}'),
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

  Future<Map<String, dynamic>> startConnectorConnect(
    String providerPath,
  ) async {
    final result = await _request(
      'GET',
      AppConfig.authApiUri('/connected-accounts/$providerPath/connect'),
    );
    return _asMap(result, 'connector authorization');
  }

  Future<void> disconnectConnector(String id) async {
    await _request(
      'DELETE',
      AppConfig.authApiUri(
        '/connected-accounts/${Uri.encodeComponent(id)}',
      ),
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

  Future<Map<String, dynamic>> updateProfile(
    Map<String, dynamic> changes,
  ) async {
    final result = await _request(
      'PATCH',
      AppConfig.authApiUri('/profile'),
      body: changes,
    );
    return _asMap(result, 'updated MAX Auth profile');
  }

  Future<Map<String, dynamic>> aiProfile() async {
    final result = await _request('GET', AppConfig.authApiUri('/profile/ai'));
    return _asMap(result, 'MAX AI personalization profile');
  }

  Future<Map<String, dynamic>> updateAiProfile(
    Map<String, dynamic> changes,
  ) async {
    final result = await _request(
      'PATCH',
      AppConfig.authApiUri('/profile/ai'),
      body: changes,
    );
    return _asMap(result, 'updated MAX AI personalization profile');
  }

  void dispose() => _client.close();
}
