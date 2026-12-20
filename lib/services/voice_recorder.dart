import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Records the learner saying a phrase and plays it back, so they can compare
/// it with the model voice. The recording stays on the device, in one
/// temporary file that the next recording overwrites.
abstract interface class VoiceRecorder {
  /// Starts recording. Returns false when the microphone is not allowed.
  Future<bool> start();

  /// Stops and returns the recording, or null when nothing was recorded.
  Future<String?> stop();

  /// Plays a recording; completes when it ends or is stopped.
  Future<void> play(String path);

  Future<void> stopPlayback();

  Future<void> dispose();
}

class DeviceVoiceRecorder implements VoiceRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  Completer<void>? _playing;

  @override
  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    await stopPlayback();
    final dir = await getTemporaryDirectory();
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: '${dir.path}/my_voice.m4a',
    );
    return true;
  }

  @override
  Future<String?> stop() async {
    if (!await _recorder.isRecording()) return null;
    final path = await _recorder.stop();
    if (path == null || !File(path).existsSync()) return null;
    return path;
  }

  @override
  Future<void> play(String path) async {
    await stopPlayback();
    final done = Completer<void>();
    _playing = done;
    final subscription = _player.onPlayerComplete.listen((_) {
      if (!done.isCompleted) done.complete();
    });
    try {
      await _player.play(DeviceFileSource(path));
      await done.future.timeout(const Duration(seconds: 60));
    } finally {
      await subscription.cancel();
      if (identical(_playing, done)) _playing = null;
    }
  }

  @override
  Future<void> stopPlayback() async {
    final playing = _playing;
    _playing = null;
    if (playing != null && !playing.isCompleted) playing.complete();
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    await _recorder.dispose();
    await _player.dispose();
  }
}
