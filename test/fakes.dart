import 'dart:async';

import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/services/image_service.dart';
import 'package:easy_languages/services/lesson_generator.dart';
import 'package:easy_languages/domain/phrase.dart';
import 'package:easy_languages/services/widget_service.dart';
import 'package:easy_languages/services/speech_service.dart';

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
  String? spoken;
  @override
  Future<void> speak(String text, {required bool slow}) async {
    spoken = text;
  }

  @override
  Future<void> stop() async {}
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
