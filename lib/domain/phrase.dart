import 'lesson.dart';

class Phrase {
  const Phrase({
    required this.id,
    required this.english,
    required this.meaning,
    required this.ipa,
    required this.context,
    required this.saved,
  });

  final String id;
  final String english;
  final String meaning;
  final String ipa;
  final String context;
  final bool saved;

  Map<String, Object> toWidgetJson() => {
    'id': id,
    'english': english,
    'meaning': meaning,
    'ipa': ipa,
  };
}

class StudyData {
  const StudyData({
    required this.phrases,
    required this.slowSpeech,
    required this.preferredId,
    required this.selectionTime,
    this.lessons = const [],
  });

  final List<Phrase> phrases;
  final bool slowSpeech;
  final String? preferredId;
  final DateTime selectionTime;
  final List<Lesson> lessons;

  List<Phrase> get savedPhrases => phrases.where((p) => p.saved).toList();

  Phrase? find(String id) {
    for (final phrase in phrases) {
      if (phrase.id == id) return phrase;
    }
    return null;
  }

  Map<String, Object?> toWidgetJson() => {
    'version': 1,
    'selectedAt': selectionTime.millisecondsSinceEpoch,
    'preferredId': preferredId,
    'phrases': savedPhrases.map((p) => p.toWidgetJson()).toList(),
  };
}

String? phraseIdFromWidgetUri(Uri? uri) {
  if (uri == null ||
      uri.scheme != 'easylanguages' ||
      uri.host != 'phrase' ||
      uri.pathSegments.length != 1 ||
      !uri.queryParameters.containsKey('homeWidget')) {
    return null;
  }
  final id = uri.pathSegments.single;
  return RegExp(r'^[a-z0-9-]{1,64}$').hasMatch(id) ? id : null;
}
