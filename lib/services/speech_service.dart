import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Looks up the server's recording of a phrase. Returns null when there is
/// none (not made yet, the server has speech off, or the network failed); the
/// caller then speaks with the device voice instead.
abstract interface class AudioFetcher {
  Future<Uint8List?> fetchAudio(String text, {required bool slow});
}

abstract interface class SpeechService {
  /// True while a phrase has been asked for but nothing is audible yet (the
  /// server's recording is still coming), so a button can show it is working.
  ValueListenable<bool> get waiting;

  Future<void> speak(String text, {required bool slow});
  Future<void> stop();

  /// Gets the recordings of these texts ready on the device, so speaking them
  /// later starts at once. Never throws and never plays anything.
  Future<void> prefetch(List<String> texts, {required bool slow});
}

class DeviceSpeechService implements SpeechService {
  @override
  final ValueListenable<bool> waiting = ValueNotifier(false);

  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  int _generation = 0;

  Future<void> _prepare() async {
    if (_ready) return;
    final rawVoices = await _tts.getVoices;
    final voices = (rawVoices as List).whereType<Map>().where(
      (voice) =>
          voice['locale']?.toString().replaceAll('_', '-').toLowerCase() ==
          'en-us',
    );
    if (voices.isEmpty) {
      throw StateError(
        'Thiết bị chưa có giọng tiếng Anh Mỹ. '
        'Hãy thêm giọng English (US) trong cài đặt giọng đọc rồi thử lại.',
      );
    }
    final voice = voices.first;
    if (Platform.isIOS) {
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.duckOthers,
      ], IosTextToSpeechAudioMode.defaultMode);
    }
    final result = await _tts.setVoice({
      'name': voice['name'].toString(),
      'locale': voice['locale'].toString(),
    });
    if (result != 1) throw StateError('Không thể chọn giọng tiếng Anh Mỹ.');
    await _tts.awaitSpeakCompletion(true);
    _ready = true;
  }

  @override
  Future<void> speak(String text, {required bool slow}) async {
    final generation = ++_generation;
    await _prepare();
    if (generation != _generation) return;
    await _tts.setSpeechRate(slow ? 0.35 : 0.5);
    if (generation != _generation) return;
    final result = await _tts.speak(text);
    if (result != 1) throw StateError('Không phát được âm thanh. Hãy thử lại.');
  }

  @override
  Future<void> stop() async {
    _generation++;
    await _tts.stop();
  }

  // The device voice is made on the spot: nothing to get ready.
  @override
  Future<void> prefetch(List<String> texts, {required bool slow}) async {}
}
