import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import 'max_api.dart';

class _AudioBytesSource extends StreamAudioSource {
  _AudioBytesSource(this.bytes, this.contentType);

  final Uint8List bytes;
  final String contentType;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = start ?? 0;
    final to = end ?? bytes.length;
    return StreamAudioResponse(
      sourceLength: bytes.length,
      contentLength: to - from,
      offset: from,
      stream: Stream.value(bytes.sublist(from, to)),
      contentType: contentType,
    );
  }
}

class MaxVoiceService {
  MaxVoiceService._() : _api = MaxApi();

  static final instance = MaxVoiceService._();

  final AudioPlayer _player = AudioPlayer();
  final MaxApi _api;
  final Map<String, MaxSpeechAudio> _cache = {};

  Future<void> speak(String text, {String voice = 'voice2'}) async {
    final clean = text.trim();
    if (clean.isEmpty) return;

    final voiceSlot = voice == 'voice1' ? '1' : '2';
    final key = '$voiceSlot:$clean';
    var audio = _cache[key];

    if (audio == null) {
      audio = await _api.synthesizeSpeech(clean, voiceSlot: voiceSlot);
      if (_cache.length >= 24) _cache.remove(_cache.keys.first);
      _cache[key] = audio;
    }

    await _player.stop();
    await _player.setAudioSource(
      _AudioBytesSource(audio.bytes, audio.contentType),
    );
    await _player.play();
  }

  Future<void> stop() => _player.stop();

  Future<void> dispose() async {
    await _player.dispose();
    _api.dispose();
  }
}
