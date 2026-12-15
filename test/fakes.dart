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
