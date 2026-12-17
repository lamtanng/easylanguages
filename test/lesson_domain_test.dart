import 'dart:ui';

import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/services/lesson_generator.dart';
import 'package:easy_languages/ui/lesson_screens.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Lesson> sample() => MockLessonGenerator(
  delay: Duration.zero,
).generate(requestId: 'r1', imagePath: 'photo.jpg');

void main() {
  test('the sample lesson passes validation', () async {
    expect(lessonProblems(await sample()), isEmpty);
  });

  test('invalid generated content is rejected before display', () async {
    final lesson = await sample();
    final broken = lesson.copyWith(
      objects: [
        LessonObject(
          id: 'x',
          word: 'x',
          wordMeaning: 'x',
          wordIpa: '/x/',
          box: const NormBox(0.8, 0.8, 0.5, 0.5), // runs outside the photo
          phrases: const [
            LessonPhrase(
              id: 'Bad Id',
              english: 'not in paragraph',
              meaning: 'm',
              ipa: '/i/',
              focus: true,
              selected: true,
            ),
          ],
        ),
      ],
    );
    final problems = lessonProblems(broken);
    expect(problems.join('\n'), contains('ngoài ảnh'));
    expect(problems.join('\n'), contains('không hợp lệ'));
    expect(problems.join('\n'), contains('thiếu cụm trọng tâm'));
    expect(
      () => validateLesson(broken),
      throwsA(isA<InvalidLessonException>()),
    );
  });

  Lesson withObjectCount(Lesson lesson, int count) => lesson.copyWith(
    objects: [
      for (var i = 0; i < count; i++)
        LessonObject(
          id: 'o$i',
          word: 'w$i',
          wordMeaning: 'm',
          wordIpa: '/w/',
          box: const NormBox(0, 0, 0.1, 0.1),
          phrases: lesson.objects.first.phrases
              .map(
                (p) => LessonPhrase(
                  id: '${p.id}-$i',
                  english: p.english,
                  meaning: p.meaning,
                  ipa: p.ipa,
                  focus: p.focus,
                  selected: p.selected,
                ),
              )
              .toList(),
        ),
    ],
  );

  test('up to eight objects are accepted by the count rule', () async {
    final lesson = await sample();
    for (final count in [5, 8]) {
      expect(
        lessonProblems(withObjectCount(lesson, count)).join(),
        isNot(contains('Có hơn')),
        reason: '$count objects',
      );
    }
  });

  test('more than eight objects is rejected', () async {
    final lesson = await sample();
    expect(
      lessonProblems(withObjectCount(lesson, 9)).join(),
      contains('hơn 8'),
    );
  });

  test('removing an object marks the paragraph stale', () async {
    final lesson = await sample();
    final removed = lesson.removeObject('laptop');
    expect(removed.retainedObjects.map((o) => o.id), ['desk', 'cup']);
    expect(removed.stale, isTrue);
    expect(removed.selectedPhrases.map((p) => p.id), [
      'at-my-desk',
      'a-cup-of-tea',
    ]);
    // Removing an unknown or already removed object changes nothing.
    expect(identical(removed.removeObject('laptop'), removed), isTrue);
    expect(identical(lesson.removeObject('nope'), lesson), isTrue);
  });

  test('regenerating keeps only the retained objects', () async {
    final generator = MockLessonGenerator(delay: Duration.zero);
    final lesson = (await sample()).removeObject('laptop');
    final fresh = await generator.regenerateParagraph(lesson);
    expect(fresh.stale, isFalse);
    expect(fresh.paragraph.english, isNot(contains('laptop')));
    expect(fresh.paragraph.sentences, hasLength(2));
    final none = lesson.removeObject('desk').removeObject('cup');
    expect(
      () => generator.regenerateParagraph(none),
      throwsA(isA<InvalidLessonException>()),
    );
  });

  test('only phrases that appear in the paragraph are bold', () async {
    final parts = (await sample()).highlightedParagraph();
    expect(parts.where((p) => p.bold).map((p) => p.text), [
      'at my desk',
      'use my laptop',
      'a cup of tea',
    ]);
    expect(parts.map((p) => p.text).join(), (await sample()).paragraph.english);
  });

  test('slugify yields ids accepted by widget deep links', () {
    expect(slugify('A cup of Tea!'), 'a-cup-of-tea');
    expect(slugify('  --hello  world-- '), 'hello-world');
    expect(slugify('x' * 100).length, 64);
  });

  test('boxes map onto the displayed image size', () {
    const size = Size(400, 200);
    expect(
      boxRect(const NormBox(0.25, 0.5, 0.5, 0.25), size),
      const Rect.fromLTWH(100, 100, 200, 50),
    );
    // Portrait image: the same fractions follow the new aspect ratio.
    expect(
      boxRect(const NormBox(0.25, 0.5, 0.5, 0.25), const Size(100, 400)),
      const Rect.fromLTWH(25, 200, 50, 100),
    );
    expect(const NormBox(0.5, 0.5, 0.6, 0.2).isValid, isFalse);
    expect(const NormBox(0, 0, 1, 1).isValid, isTrue);
  });
}
