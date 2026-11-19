import 'dart:convert';
import 'dart:typed_data';
import 'package:just_audio/just_audio.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class _AudioBytesSource extends StreamAudioSource {
  _AudioBytesSource(this.bytes);
  final Uint8List bytes;
  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = start ?? 0;
    final to = end ?? bytes.length;
    return StreamAudioResponse(
      sourceLength: bytes.length,
      contentLength: to - from,
      offset: from,
      stream: Stream.value(bytes.sublist(from, to)),
      contentType: 'audio/mpeg',
    );
  }
}

class MaxVoiceService {
  MaxVoiceService._();
  static final instance = MaxVoiceService._();
  final AudioPlayer _player = AudioPlayer();
  final Map<String,Uint8List> _cache={};

  Future<void> speak(String text, {String voice = 'voice2'}) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final key='$voice:$clean';
    var bytes=_cache[key];
    if(bytes==null){
      final response = await http.post(
        Uri.parse('${AppConfig.webBase}/api/elevenlabs-tts'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'audio/mpeg',
          'Origin': AppConfig.webBase,
        },
        body: jsonEncode({
          'text': clean.length > 3000 ? clean.substring(0, 3000) : clean,
          'voiceSlot': voice == 'voice1' ? '1' : '2',
          'modelId': 'eleven_multilingual_v2',
        }),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('MAX voice could not generate audio (${response.statusCode}).');
      }
      bytes=response.bodyBytes;
      if(_cache.length>=24)_cache.remove(_cache.keys.first);
      _cache[key]=bytes;
    }
    await _player.stop();
    await _player.setAudioSource(_AudioBytesSource(bytes!));
    await _player.play();
  }

  Future<void> stop() => _player.stop();
  Future<void> dispose() => _player.dispose();
}
