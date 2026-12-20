import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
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
    this.fetchTimeout = const Duration(seconds: 20),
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

  @override
  final ValueNotifier<bool> waiting = ValueNotifier(false);

  /// The server makes one recording per sentence, so a paragraph is spoken
  /// sentence by sentence: all are fetched at once, and the first plays as
  /// soon as it arrives while the others are still coming. A sentence with no
  /// recording, and the ones after it, are read in the device voice.
  @override
  Future<void> speak(String text, {required bool slow}) async {
    final generation = ++_generation;
    final parts = _sentences(text);
    final loading = [for (final part in parts) _audioFor(part, slow)];
    waiting.value = true;
    try {
      for (var i = 0; i < parts.length; i++) {
        final wav = await loading[i];
        // Stopped, or another phrase was started, while the audio was loading.
        if (generation != _generation) return;
        if (wav == null) {
          waiting.value = false;
          await fallback.speak(parts.sublist(i).join(' '), slow: slow);
          return;
        }
        waiting.value = false;
        await player.play(wav);
        if (generation != _generation) return;
        // The next sentence may still be loading: the button waits again.
        waiting.value = true;
      }
    } finally {
      if (generation == _generation) waiting.value = false;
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

  @override
  Future<void> prefetch(List<String> texts, {required bool slow}) async {
    final parts = [for (final text in texts) ..._sentences(text)];
    await Future.wait([for (final part in parts) _audioFor(part, slow)]);
  }

  /// Downloads in progress, so a tap during a prefetch waits for the same
  /// download instead of starting a second one.
  final _inFlight = <String, Future<Uint8List?>>{};

  Future<Uint8List?> _audioFor(String text, bool slow) {
    final key = '${slow ? 'slow' : 'normal'}|$text';
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // most recently used goes last
      return Future.value(cached);
    }
    return _inFlight[key] ??= _download(key, text, slow).whenComplete(() {
      // A block, not an arrow: removing returns this very future, and
      // whenComplete would wait for it forever.
      _inFlight.remove(key);
    });
  }

  Future<Uint8List?> _download(String key, String text, bool slow) async {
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
