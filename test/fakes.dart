import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/services/image_service.dart';
import 'package:easy_languages/services/lesson_generator.dart';
import 'package:easy_languages/domain/phrase.dart';
import 'package:easy_languages/services/widget_service.dart';
import 'package:easy_languages/services/speech_service.dart';
import 'package:easy_languages/services/onboarding_store.dart';
import 'package:easy_languages/services/voice_recorder.dart';

class FakeWidgetService implements WidgetService {
  bool fail = false;
  Uri? initial;
  StudyData? published;
  @override
  bool get supported => true;
  @override
  Stream<Uri?> get links => const Stream.empty();
  @override
  Future<Uri?> initialLink() async => initial;
  @override
  Future<void> publish(StudyData data) async {
    if (fail) throw StateError('Bridge unavailable');
    published = data;
  }
}

class FakeSpeechService implements SpeechService {
  @override
  final ValueListenable<bool> waiting = ValueNotifier(false);
  final prefetched = <String>[];
  @override
  Future<void> prefetch(List<String> texts, {required bool slow}) async {
    prefetched.addAll(texts);
  }

  String? spoken;
  @override
  Future<void> speak(String text, {required bool slow}) async {
    spoken = text;
  }

  @override
  Future<void> stop() async {}
}

/// A recorder that needs no microphone: [allowed] decides the permission.
class FakeVoiceRecorder implements VoiceRecorder {
  bool allowed = true;
  bool recording = false;
  String? played;
  @override
  Future<bool> start() async {
    if (!allowed) return false;
    recording = true;
    return true;
  }

  @override
  Future<String?> stop() async {
    if (!recording) return null;
    recording = false;
    return 'my_voice.m4a';
  }

  @override
  Future<void> play(String path) async {
    played = path;
  }

  @override
  Future<void> stopPlayback() async {}

  @override
  Future<void> dispose() async {}
}

/// Remembers the welcome in memory; tests start as if it was already seen.
class FakeOnboardingStore implements OnboardingStore {
  FakeOnboardingStore({this.done = true});
  bool done;
  @override
  Future<bool> seen() async => done;
  @override
  Future<void> markSeen() async => done = true;
}

class FakeImageSource implements ImageSourceService {
  PickResult next = const PickedPhoto('photo.jpg');
  int calls = 0;
  @override
  Future<PickResult> pick(PhotoSource source) async {
    calls++;
    return next;
  }
}

class FakeImageStore implements ImageStore {
  bool fail = false;
  final stored = <String>[];
  final deleted = <String>[];
  @override
  Future<String> persist(String sourcePath, String name) async {
    if (fail) throw StateError('disk full');
    final target = 'stored/$name.jpg';
    stored.add(target);
    return target;
  }

  @override
  Future<void> delete(String storedPath) async => deleted.add(storedPath);
}

/// Counts calls and can be told to fail or to wait, so tests can observe
/// double taps and retries without real delays.
class FakeLessonGenerator implements LessonGenerator {
  int generateCalls = 0;
  int regenerateCalls = 0;
  int quotaCalls = 0;
  bool fail = false;

  /// When set, generate/regenerate throw this instead of working.
  LessonGenerationException? failWith;
  GeneratorQuota? quotaValue;
  Completer<void>? gate;

  final _real = MockLessonGenerator(delay: Duration.zero);

  @override
  Future<Lesson> generate({
    required String requestId,
    required String imagePath,
  }) async {
    generateCalls++;
    await gate?.future;
    if (failWith != null) throw failWith!;
    if (fail) throw StateError('provider down');
    return _real.generate(requestId: requestId, imagePath: imagePath);
  }

  @override
  Future<Lesson> regenerateParagraph(Lesson lesson) async {
    regenerateCalls++;
    if (failWith != null) throw failWith!;
    return _real.regenerateParagraph(lesson);
  }

  @override
  Future<GeneratorQuota?> quota() async {
    quotaCalls++;
    return quotaValue;
  }
}
