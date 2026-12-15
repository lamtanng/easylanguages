import '../domain/lesson.dart';

/// Daily allowance reported by the backend.
class GeneratorQuota {
  const GeneratorQuota({
    required this.limit,
    required this.used,
    required this.remaining,
    this.resetsAt,
  });

  final int limit;
  final int used;
  final int remaining;

  /// When the allowance renews, if the backend said so.
  final DateTime? resetsAt;
}

/// A failure the learner can understand. [message] is ready to show;
/// [retryable] is false when trying the same photo again cannot help.
class LessonGenerationException implements Exception {
  const LessonGenerationException(
    this.code,
    this.message, {
    this.retryable = true,
    this.quota,
  });

  final String code;
  final String message;
  final bool retryable;
  final GeneratorQuota? quota;

  @override
  String toString() => 'LessonGenerationException($code)';
}

/// Turns a confirmed photo into a lesson. The UI only depends on this
/// interface and the product's own [Lesson] model, never on a provider's
/// response format, so a real vision/LLM backend can be plugged in later.
abstract interface class LessonGenerator {
  Future<Lesson> generate({
    required String requestId,
    required String imagePath,
  });

  /// Rebuilds only the paragraph for the objects that are still retained.
  /// It must not analyse the image again (spec US-09).
  Future<Lesson> regenerateParagraph(Lesson lesson);

  /// Remaining daily allowance, or null when there is no limit to show.
  Future<GeneratorQuota?> quota();
}

/// Prototype generator: ignores the photo and always returns the same sample
/// lesson. The UI says so; it must never be presented as real recognition.
class MockLessonGenerator implements LessonGenerator {
  MockLessonGenerator({this.delay = const Duration(milliseconds: 900)});

  final Duration delay;

  static const _sentences = <String, Sentence>{
    'desk': Sentence(
      english: 'I sit at my desk in the morning.',
      vietnamese: 'Buổi sáng, tôi ngồi ở bàn làm việc của mình.',
      ipa: '/aɪ sɪt æt maɪ desk ɪn ðə ˈmɔːrnɪŋ/',
    ),
    'laptop': Sentence(
      english: 'I use my laptop to check my emails.',
      vietnamese: 'Tôi dùng máy tính xách tay để kiểm tra email.',
      ipa: '/aɪ juːz maɪ ˈlæptɑːp tuː tʃek maɪ ˈiːmeɪlz/',
    ),
    'cup': Sentence(
      english: 'I drink a cup of tea before I start working.',
      vietnamese: 'Tôi uống một tách trà trước khi bắt đầu làm việc.',
      ipa: '/aɪ drɪŋk ə kʌp əv tiː bɪˈfɔːr aɪ stɑːrt ˈwɜːrkɪŋ/',
    ),
  };

  static List<LessonObject> sampleObjects() => const [
    LessonObject(
      id: 'desk',
      word: 'desk',
      wordMeaning: 'bàn làm việc',
      wordIpa: '/desk/',
      box: NormBox(0.04, 0.58, 0.92, 0.38),
      phrases: [
        LessonPhrase(
          id: 'at-my-desk',
          english: 'at my desk',
          meaning: 'ở bàn làm việc của tôi',
          ipa: '/æt maɪ desk/',
          focus: true,
          selected: true,
        ),
        LessonPhrase(
          id: 'work-at-a-desk',
          english: 'work at a desk',
          meaning: 'làm việc ở bàn',
          ipa: '/wɜːrk æt ə desk/',
          focus: false,
          selected: false,
        ),
      ],
    ),
    LessonObject(
      id: 'laptop',
      word: 'laptop',
      wordMeaning: 'máy tính xách tay',
      wordIpa: '/ˈlæptɑːp/',
      box: NormBox(0.28, 0.28, 0.36, 0.3),
      phrases: [
        LessonPhrase(
          id: 'use-my-laptop',
          english: 'use my laptop',
          meaning: 'sử dụng máy tính xách tay của tôi',
          ipa: '/juːz maɪ ˈlæptɑːp/',
          focus: true,
          selected: true,
        ),
        LessonPhrase(
          id: 'open-my-laptop',
          english: 'open my laptop',
          meaning: 'mở máy tính xách tay của tôi',
          ipa: '/ˈoʊpən maɪ ˈlæptɑːp/',
          focus: false,
          selected: false,
        ),
      ],
    ),
    LessonObject(
      id: 'cup',
      word: 'cup',
      wordMeaning: 'tách, cốc',
      wordIpa: '/kʌp/',
      box: NormBox(0.7, 0.36, 0.16, 0.22),
      phrases: [
        LessonPhrase(
          id: 'a-cup-of-tea',
          english: 'a cup of tea',
          meaning: 'một tách trà',
          ipa: '/ə kʌp əv tiː/',
          focus: true,
          selected: true,
        ),
        LessonPhrase(
          id: 'drink-a-cup-of-tea',
          english: 'drink a cup of tea',
          meaning: 'uống một tách trà',
          ipa: '/drɪŋk ə kʌp əv tiː/',
          focus: false,
          selected: false,
        ),
      ],
    ),
  ];

  @override
  Future<Lesson> generate({
    required String requestId,
    required String imagePath,
  }) async {
    await Future<void>.delayed(delay);
    final objects = sampleObjects();
    final lesson = Lesson(
      id: 'lesson-$requestId',
      requestId: requestId,
      imagePath: imagePath,
      createdAt: DateTime.now(),
      objects: objects,
      paragraph: LessonParagraph([for (final o in objects) _sentences[o.id]!]),
    );
    validateLesson(lesson);
    return lesson;
  }

  @override
  Future<GeneratorQuota?> quota() async => null;

  @override
  Future<Lesson> regenerateParagraph(Lesson lesson) async {
    await Future<void>.delayed(delay);
    final retained = lesson.retainedObjects;
    if (retained.isEmpty) {
      throw const InvalidLessonException(['Không còn đồ vật nào.']);
    }
    final rebuilt = lesson.copyWith(
      paragraph: LessonParagraph([
        for (final o in retained)
          if (_sentences[o.id] != null) _sentences[o.id]!,
      ]),
      stale: false,
    );
    validateLesson(rebuilt);
    return rebuilt;
  }
}
