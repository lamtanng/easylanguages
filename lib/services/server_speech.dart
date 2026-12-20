import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

import 'speech_service.dart';

/// Plays a WAV file held in memory. [play] finishes when playback ends or
/// [stop] is called.
abstract interface class WavPlayer {
  Future<void> play(Uint8List wav);
  Future<void> stop();
}

/// Speaks with the backend's Kokoro voice and falls back to [fallback] (the
/// device voice) whenever the server has no audio for the text, so a phrase
/// is never silent.
class ServerSpeechService implements SpeechService {
  ServerSpeechService({
    required this.fetcher,
    required this.player,
    required this.fallback,
    this.fetchTimeout = const Duration(seconds: 8),
    this.cacheSize = 40,
  });

  final AudioFetcher fetcher;
  final WavPlayer player;
  final SpeechService fallback;

  /// How long to wait for the server before using the device voice.
  final Duration fetchTimeout;
  final int cacheSize;

  /// Recently played audio, so listening again does not download it again.
  final _cache = <String, Uint8List>{};
  int _generation = 0;

  /// The server makes one recording per sentence, so a paragraph is spoken
  /// sentence by sentence. If any sentence has no recording the whole text is
  /// read in the device voice, rather than switching voices half way.
  @override
  Future<void> speak(String text, {required bool slow}) async {
    final generation = ++_generation;
    final parts = _sentences(text);
    final wavs = await Future.wait(parts.map((part) => _audioFor(part, slow)));
    // Stopped, or another phrase was started, while the audio was loading.
    if (generation != _generation) return;
    if (wavs.contains(null)) {
      await fallback.speak(text, slow: slow);
      return;
    }
    for (final wav in wavs) {
      if (generation != _generation) return;
      await player.play(wav!);
    }
  }

  static final _sentenceBreak = RegExp(r'(?<=[.!?])\s+');

  static List<String> _sentences(String text) {
    final parts = text
        .split(_sentenceBreak)
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? [text] : parts;
  }

  @override
  Future<void> stop() async {
    _generation++;
    await player.stop();
    await fallback.stop();
  }

  Future<Uint8List?> _audioFor(String text, bool slow) async {
    final key = '${slow ? 'slow' : 'normal'}|$text';
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // most recently used goes last
      return cached;
    }
    Uint8List? wav;
    try {
      wav = await fetcher.fetchAudio(text, slow: slow).timeout(fetchTimeout);
    } on Object {
      wav = null;
    }
    if (wav == null || wav.isEmpty) return null;
    _cache[key] = wav;
    while (_cache.length > cacheSize) {
      _cache.remove(_cache.keys.first);
    }
    return wav;
  }
}

/// [WavPlayer] on top of the audioplayers package. The audio goes through one
/// temporary file, which is overwritten by the next phrase.
class AudioPlayersWavPlayer implements WavPlayer {
  final AudioPlayer _player = AudioPlayer();
  Completer<void>? _playing;

  @override
  Future<void> play(Uint8List wav) async {
    await stop();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/server_speech.wav');
    await file.writeAsBytes(wav, flush: true);

    final done = Completer<void>();
    _playing = done;
    final subscription = _player.onPlayerComplete.listen((_) {
      if (!done.isCompleted) done.complete();
    });
    try {
      await _player.play(DeviceFileSource(file.path));
      // If the platform never reports the end, give up a little after the
      // length of the recording instead of waiting forever.
      await done.future.timeout(_lengthOf(wav) + const Duration(seconds: 5));
    } finally {
      await subscription.cancel();
      if (identical(_playing, done)) _playing = null;
    }
  }

  @override
  Future<void> stop() async {
    final playing = _playing;
    _playing = null;
    if (playing != null && !playing.isCompleted) playing.complete();
    await _player.stop();
  }

  Future<void> dispose() => _player.dispose();

  /// Length of a 16-bit PCM WAV from its header (byte rate at offset 28).
  static Duration _lengthOf(Uint8List wav) {
    if (wav.length <= 44) return const Duration(seconds: 30);
    final byteRate = ByteData.sublistView(wav).getUint32(28, Endian.little);
    if (byteRate == 0) return const Duration(seconds: 30);
    return Duration(milliseconds: ((wav.length - 44) * 1000 / byteRate).ceil());
  }
}
