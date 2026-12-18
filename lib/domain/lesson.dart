import 'dart:convert';

/// Position of an object inside the (orientation-normalised) photo.
/// All values are fractions of the image size, so they survive resizing.
class NormBox {
  const NormBox(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  bool get isValid =>
      left >= 0 &&
      top >= 0 &&
      width > 0 &&
      height > 0 &&
      left + width <= 1.0001 &&
      top + height <= 1.0001;
}

/// A single spot on the photo that identifies an object, as fractions of the
/// image size. Easier for a vision model to give than a box, and a small
/// error still lands on the object.
class NormPoint {
  const NormPoint(this.x, this.y);

  final double x;
  final double y;

  bool get isValid => x >= 0 && x <= 1 && y >= 0 && y <= 1;
}

class LessonPhrase {
  const LessonPhrase({
    required this.id,
    required this.english,
    required this.meaning,
    required this.ipa,
    required this.focus,
    required this.selected,
  });

  /// Stable slug, also used as the phrase id in the study library and in
  /// widget deep links, so it must match `^[a-z0-9-]{1,64}$`.
  final String id;
  final String english;
  final String meaning;
  final String ipa;

  /// The phrase that the paragraph is built around.
  final bool focus;

  /// Whether the learner chose it for study (and so for the widget).
  final bool selected;

  LessonPhrase copyWith({bool? selected}) => LessonPhrase(
    id: id,
    english: english,
    meaning: meaning,
    ipa: ipa,
    focus: focus,
    selected: selected ?? this.selected,
  );
}

class LessonObject {
  const LessonObject({
    required this.id,
    required this.word,
    required this.wordMeaning,
    required this.wordIpa,
    required this.box,
    required this.phrases,
    this.point,
    this.retained = true,
  });

  final String id;
  final String word;
  final String wordMeaning;
  final String wordIpa;
  final NormBox box;

  /// Where the object is, when the server gave a point. Lessons saved before
  /// points existed only have [box].
  final NormPoint? point;
  final List<LessonPhrase> phrases;
  final bool retained;

  /// The spot the label arrow points at: the point, else the centre of the box.
  NormPoint get anchor =>
      point ?? NormPoint(box.left + box.width / 2, box.top + box.height / 2);

  LessonObject copyWith({bool? retained, List<LessonPhrase>? phrases}) =>
      LessonObject(
        id: id,
        word: word,
        wordMeaning: wordMeaning,
        wordIpa: wordIpa,
        box: box,
        point: point,
        phrases: phrases ?? this.phrases,
        retained: retained ?? this.retained,
      );
}

class Sentence {
  const Sentence({
    required this.english,
    required this.vietnamese,
    required this.ipa,
  });

  final String english;
  final String vietnamese;
  final String ipa;

  Map<String, String> toJson() => {
    'english': english,
    'vietnamese': vietnamese,
    'ipa': ipa,
  };

  factory Sentence.fromJson(Map<String, Object?> json) => Sentence(
    english: json['english']! as String,
    vietnamese: json['vietnamese']! as String,
    ipa: json['ipa']! as String,
  );
}

class LessonParagraph {
  const LessonParagraph(this.sentences);

  final List<Sentence> sentences;

  String get english => sentences.map((s) => s.english).join(' ');
  String get vietnamese => sentences.map((s) => s.vietnamese).join(' ');

  String toJsonString() =>
      jsonEncode(sentences.map((s) => s.toJson()).toList());

  factory LessonParagraph.fromJsonString(String raw) => LessonParagraph(
    (jsonDecode(raw) as List)
        .map((e) => Sentence.fromJson((e as Map).cast<String, Object?>()))
        .toList(),
  );
}

class Lesson {
  const Lesson({
    required this.id,
    required this.requestId,
    required this.imagePath,
    required this.createdAt,
    required this.objects,
    required this.paragraph,
    this.stale = false,
  });

  final String id;

  /// Identifies one generation request; saving twice with the same value
  /// never creates a second lesson.
  final String requestId;
  final String imagePath;
  final DateTime createdAt;
  final List<LessonObject> objects;
  final LessonParagraph paragraph;

  /// True when an object was removed and the paragraph no longer matches.
  final bool stale;

  List<LessonObject> get retainedObjects =>
      objects.where((o) => o.retained).toList();

  List<LessonPhrase> get selectedPhrases => [
    for (final object in retainedObjects)
      for (final phrase in object.phrases)
        if (phrase.selected) phrase,
  ];

  LessonObject? objectById(String id) {
    for (final object in objects) {
      if (object.id == id) return object;
    }
    return null;
  }

  Lesson copyWith({
    List<LessonObject>? objects,
    LessonParagraph? paragraph,
    bool? stale,
  }) => Lesson(
    id: id,
    requestId: requestId,
    imagePath: imagePath,
    createdAt: createdAt,
    objects: objects ?? this.objects,
    paragraph: paragraph ?? this.paragraph,
    stale: stale ?? this.stale,
  );

  /// Drops one object. The paragraph is kept but flagged as out of date when
  /// it was written around that object's focus phrase (spec US-09).
  Lesson removeObject(String objectId) {
    final target = objectById(objectId);
    if (target == null || !target.retained) return this;
    final paragraphText = paragraph.english.toLowerCase();
    final usedInParagraph = target.phrases.any(
      (p) => p.focus && paragraphText.contains(p.english.toLowerCase()),
    );
    return copyWith(
      objects: [
        for (final o in objects)
          o.id == objectId ? o.copyWith(retained: false) : o,
      ],
      stale: stale || usedInParagraph,
    );
  }

  Lesson setSelected(String phraseId, bool selected) => copyWith(
    objects: [
      for (final o in objects)
        o.copyWith(
          phrases: [
            for (final p in o.phrases)
              p.id == phraseId ? p.copyWith(selected: selected) : p,
          ],
        ),
    ],
  );

  /// Segments of the paragraph for rendering: focus phrases come back with
  /// `bold == true`. Matching is case-insensitive on the learned form.
  List<({String text, bool bold})> highlightedParagraph() => [
    for (final part in linkedParagraph()) (text: part.text, bold: part.bold),
  ];

  /// Like [highlightedParagraph], and each bold segment also names the object
  /// its phrase belongs to, so a tap on it can open that object.
  List<({String text, bool bold, String? objectId})> linkedParagraph() {
    final text = paragraph.english;
    final owners = <String, String>{};
    for (final o in retainedObjects) {
      for (final p in o.phrases) {
        if (p.focus) owners.putIfAbsent(p.english.toLowerCase(), () => o.id);
      }
    }
    if (owners.isEmpty) return [(text: text, bold: false, objectId: null)];
    // Longest first, so a phrase is never cut short by a shorter one.
    final phrases = owners.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final pattern = RegExp(
      phrases.map(RegExp.escape).join('|'),
      caseSensitive: false,
    );
    final result = <({String text, bool bold, String? objectId})>[];
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        result.add((
          text: text.substring(cursor, match.start),
          bold: false,
          objectId: null,
        ));
      }
      final shown = match.group(0)!;
      result.add((
        text: shown,
        bold: true,
        objectId: owners[shown.toLowerCase()],
      ));
      cursor = match.end;
    }
    if (cursor < text.length) {
      result.add((text: text.substring(cursor), bold: false, objectId: null));
    }
    return result;
  }
}

class InvalidLessonException implements Exception {
  const InvalidLessonException(this.problems);
  final List<String> problems;

  @override
  String toString() => 'InvalidLessonException: ${problems.join('; ')}';
}

final _idPattern = RegExp(r'^[a-z0-9-]{1,64}$');

String slugify(String text) {
  final slug = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.length > 64 ? slug.substring(0, 64) : slug;
}

/// Checks a generated lesson before it is shown (spec 10.2). A schema-valid
/// answer is not proof that the English or IPA is right; that needs a
/// separate language review.
List<String> lessonProblems(Lesson lesson, {int maxObjects = 8}) {
  final problems = <String>[];
  final objects = lesson.retainedObjects;
  if (objects.isEmpty) problems.add('Không có đồ vật nào.');
  if (objects.length > maxObjects) {
    problems.add('Có hơn $maxObjects đồ vật.');
  }
  final paragraphText = lesson.paragraph.english.toLowerCase();
  final seenPhrases = <String>{};
  final seenObjects = <String>{};
  for (final object in objects) {
    if (!seenObjects.add(object.id)) {
      problems.add('Trùng mã đồ vật ${object.id}.');
    }
    if (object.word.trim().isEmpty ||
        object.wordMeaning.trim().isEmpty ||
        object.wordIpa.trim().isEmpty) {
      problems.add('Đồ vật ${object.id} thiếu từ, nghĩa hoặc IPA.');
    }
    if (!object.box.isValid) {
      problems.add('Khung của ${object.id} nằm ngoài ảnh.');
    }
    if (object.point != null && !object.point!.isValid) {
      problems.add('Điểm chỉ của ${object.id} nằm ngoài ảnh.');
    }
    if (object.phrases.isEmpty || object.phrases.length > 2) {
      problems.add('Đồ vật ${object.id} phải có 1 đến 2 cụm.');
    }
    if (!object.phrases.any((p) => p.focus)) {
      problems.add('Đồ vật ${object.id} chưa có cụm trọng tâm.');
    }
    for (final phrase in object.phrases) {
      if (!_idPattern.hasMatch(phrase.id)) {
        problems.add('Mã cụm "${phrase.id}" không hợp lệ.');
      }
      if (!seenPhrases.add(phrase.id)) {
        problems.add('Cụm "${phrase.id}" bị trùng.');
      }
      if (phrase.english.trim().isEmpty ||
          phrase.meaning.trim().isEmpty ||
          phrase.ipa.trim().isEmpty) {
        problems.add('Cụm "${phrase.id}" thiếu nội dung.');
      }
      if (phrase.focus &&
          !paragraphText.contains(phrase.english.toLowerCase())) {
        problems.add('Đoạn văn thiếu cụm trọng tâm "${phrase.english}".');
      }
    }
  }
  final sentences = lesson.paragraph.sentences;
  if (sentences.isEmpty || sentences.length > 6) {
    problems.add('Đoạn văn phải có từ 1 đến 6 câu.');
  }
  for (final sentence in sentences) {
    if (sentence.english.trim().isEmpty ||
        sentence.vietnamese.trim().isEmpty ||
        sentence.ipa.trim().isEmpty) {
      problems.add('Một câu trong đoạn văn thiếu bản dịch hoặc IPA.');
    }
  }
  return problems;
}

void validateLesson(Lesson lesson) {
  final problems = lessonProblems(lesson);
  if (problems.isNotEmpty) throw InvalidLessonException(problems);
}
