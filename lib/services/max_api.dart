import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import 'auth_service.dart';

class MaxApi {
  MaxApi({MaxAuthService? auth}) : _auth = auth ?? MaxAuthService.instance;
  final MaxAuthService _auth;
  final http.Client _client = http.Client();

  Future<Map<String,String>> _headers() async => {
    'Accept':'application/json','Content-Type':'application/json',
    'Authorization':'Bearer ${await _auth.requireAccessToken()}',
  };

  dynamic _decode(http.Response response) {
    dynamic data;
    try { data = jsonDecode(utf8.decode(response.bodyBytes)); } catch (_) { data = <String,dynamic>{}; }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = data is Map ? ((data['error'] is Map ? data['error']['message'] : data['error']) ?? data['message']) : null;
      throw Exception(message?.toString() ?? 'MAX request failed (${response.statusCode}).');
    }
    return data is Map && data['data'] != null ? data['data'] : data;
  }

  Future<Map<String,dynamic>> botpressReply(String message,String conversationId) async {
    final response=await _client.post(Uri.parse('${AppConfig.webBase}/api/botpress-chat'),
      headers:{...await _headers(),'Origin':AppConfig.webBase},
      body:jsonEncode({'message':message,'conversationId':conversationId}));
    return Map<String,dynamic>.from(_decode(response) as Map);
  }

  Future<Map<String,dynamic>> visionReply(String message,List<Map<String,String>> images,String fileContext,{List<Map<String,String>> history=const []}) async {
    final response=await _client.post(Uri.parse('${AppConfig.webBase}/api/vision-chat'),
      headers:{...await _headers(),'Origin':AppConfig.webBase},
      body:jsonEncode({'message':message,'images':images,'fileContext':fileContext,'history':history}));
    return Map<String,dynamic>.from(_decode(response) as Map);
  }

  Future<List<Map<String,dynamic>>> conversations() async {
    final r = await _client.get(Uri.parse('${AppConfig.backendBase}/conversations'),headers:await _headers());
    final d = _decode(r); final list = d is List ? d : (d['conversations'] as List? ?? const []);
    return list.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();
  }

  Future<Map<String,dynamic>> createConversation() async {
    final r = await _client.post(Uri.parse('${AppConfig.backendBase}/conversations'),headers:await _headers(),body:jsonEncode({'title':'New chat'}));
    return Map<String,dynamic>.from(_decode(r) as Map);
  }

  Future<Map<String,dynamic>> conversation(String id) async {
    final r = await _client.get(Uri.parse('${AppConfig.backendBase}/conversations/$id'),headers:await _headers());
    return Map<String,dynamic>.from(_decode(r) as Map);
  }

  Stream<String> sendMessage(String id,String content,{void Function(Map<String,dynamic>)? onCompleted}) async* {
    final request = http.Request('POST',Uri.parse('${AppConfig.backendBase}/conversations/$id/messages/stream'));
    request.headers.addAll(await _headers());
    request.headers['Accept']='text/event-stream';
    request.body=jsonEncode({'content':content});
    final response=await _client.send(request);
    if(response.statusCode<200||response.statusCode>=300){
      final raw=await response.stream.bytesToString();
      dynamic p; try{p=jsonDecode(raw);}catch(_){p=null;}
      final message=p is Map?((p['error'] is Map?p['error']['message']:p['error'])??p['message']):null;
      throw Exception(message?.toString()??'MAX could not send this message (${response.statusCode}).');
    }
    var eventName='message';
    await for(final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())){
      if(line.startsWith('event:')){eventName=line.substring(6).trim();}
      else if(line.startsWith('data:')){
        final raw=line.substring(5).trim(); if(raw.isEmpty)continue;
        if(eventName=='text_delta'){
          dynamic p;try{p=jsonDecode(raw);}catch(_){p={'text':raw};}
          if(p is Map&&p['text'] is String)yield p['text'] as String;
        } else if(eventName=='response_completed'){
          dynamic p;try{p=jsonDecode(raw);}catch(_){p=<String,dynamic>{};}
          if(p is Map)onCompleted?.call(Map<String,dynamic>.from(p));
        } else if(eventName=='response_error'){
          dynamic p;try{p=jsonDecode(raw);}catch(_){p=<String,dynamic>{};}
          throw Exception(p['message']?.toString()??'MAX response failed.');
        }
        eventName='message';
      }
    }
  }

  Future<Map<String,dynamic>> executeConfirmedAction(String id) async {
    final headers=await _headers();
    final confirm=await _client.post(Uri.parse('${AppConfig.backendBase}/confirmations/$id/confirm'),headers:headers,body:jsonEncode({}));
    _decode(confirm);
    final execute=await _client.post(Uri.parse('${AppConfig.backendBase}/confirmations/$id/execute'),headers:headers,body:jsonEncode({}));
    return Map<String,dynamic>.from(_decode(execute) as Map);
  }

  Future<void> cancelConfirmation(String id) async {
    final response=await _client.post(Uri.parse('${AppConfig.backendBase}/confirmations/$id/cancel'),headers:await _headers(),body:jsonEncode({}));
    _decode(response);
  }

  Future<Map<String,dynamic>> generateFile(String prompt) async {
    final response=await _client.post(Uri.parse('${AppConfig.webBase}/api/create-file'),
      headers:{...await _headers(),'Origin':AppConfig.webBase},body:jsonEncode({'prompt':prompt}));
    return Map<String,dynamic>.from(_decode(response) as Map);
  }

  Future<Map<String,dynamic>> generateImage(String prompt) async {
    final response=await _client.post(Uri.parse('${AppConfig.webBase}/api/generate-image'),
      headers:{...await _headers(),'Origin':AppConfig.webBase},
      body:jsonEncode({'prompt':prompt}));
    return Map<String,dynamic>.from(_decode(response) as Map);
  }

  Future<void> recordMessages(String conversationId,List<Map<String,dynamic>> messages) async {
    final response=await _client.post(Uri.parse('${AppConfig.backendBase}/conversations/$conversationId/messages/record'),
      headers:await _headers(),body:jsonEncode({'messages':messages}));
    _decode(response);
  }

  Future<void> deleteMemory(String id) async {
    final response=await _client.delete(Uri.parse('${AppConfig.backendBase}/memories/$id'),headers:await _headers());
    _decode(response);
  }

  Future<List<Map<String,dynamic>>> memories() async {
    final r=await _client.get(Uri.parse('${AppConfig.backendBase}/memories'),headers:await _headers());
    final d=_decode(r);final list=d is List?d:(d['memories'] as List? ?? const []);
    return list.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();
  }

  Future<dynamic> homeRequest(String path,{String method='GET',Map<String,dynamic>? body}) async {
    final response=await _client.post(Uri.parse('${AppConfig.webBase}/api/home'),
      headers:{...await _headers(),'Origin':AppConfig.webBase},
      body:jsonEncode({'path':path,'method':method,if(body!=null)'body':body}));
    return _decode(response);
  }

  Future<Map<String,dynamic>> startConnectorConnect(String providerPath) async {
    final response=await _client.get(Uri.parse('${AppConfig.authBase}/connected-accounts/$providerPath/connect'),headers:await _headers());
    return Map<String,dynamic>.from(_decode(response) as Map);
  }

  Future<void> disconnectConnector(String id) async {
    final response=await _client.delete(Uri.parse('${AppConfig.authBase}/connected-accounts/$id'),headers:await _headers());
    _decode(response);
  }

  Future<List<Map<String,dynamic>>> connectedAccounts() async {
    final r=await _client.get(Uri.parse('${AppConfig.authBase}/connected-accounts'),headers:await _headers());
    final d=_decode(r);
    final list=d is List?d:(d is Map?(d['accounts']??d['connectedApps']??d['apps']??[]):[]);
    return list is List?list.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList():[];
  }

  void dispose()=>_client.close();
}
