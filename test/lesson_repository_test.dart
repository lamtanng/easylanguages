import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:easy_languages/data/lesson_repository.dart';
import 'package:easy_languages/data/study_repository.dart';
import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/services/lesson_generator.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Lesson> sample(String requestId) => MockLessonGenerator(
  delay: Duration.zero,
).generate(requestId: requestId, imagePath: 'stored/$requestId.jpg');

void main() {
  late StudyDatabase database;
  late StudyRepository repository;

  setUp(() {
    database = StudyDatabase(NativeDatabase.memory());
    repository = StudyRepository(database);
  });
  tearDown(() => database.close());

  test('saving a lesson stores it and adds only the chosen phrases', () async {
    final id = await repository.saveLesson(await sample('a'));
    final data = await repository.load();
    expect(data.lessons.single.id, id);
    final lesson = data.lessons.single;
    expect(lesson.objects.map((o) => o.word), ['desk', 'laptop', 'cup']);
    expect(lesson.paragraph.sentences, hasLength(3));
    expect(lesson.objects.first.box.width, closeTo(0.92, 1e-9));
    // The three focus phrases were chosen; the second phrase of each was not.
    expect(lesson.selectedPhrases, hasLength(3));
    expect(data.find('open-my-laptop'), isNull);
  });

  test('saving the same request twice does not duplicate anything', () async {
    final lesson = await sample('same');
    final first = await repository.saveLesson(lesson);
    final second = await repository.saveLesson(lesson);
    expect(second, first);
    expect((await repository.load()).lessons, hasLength(1));
  });

  test('a stale or invalid lesson is never stored', () async {
    final lesson = (await sample('s')).removeObject('laptop');
    expect(
      () => repository.saveLesson(lesson),
      throwsA(isA<InvalidLessonException>()),
    );
    expect((await repository.load()).lessons, isEmpty);
  });

  test(
    'selecting a new phrase adds it to the library and widget set',
    () async {
      final lesson = (await sample('n')).setSelected('open-my-laptop', true);
      await repository.saveLesson(lesson);
      final data = await repository.load();
      expect(data.find('open-my-laptop')!.saved, isTrue);
      expect(data.savedPhrases.map((p) => p.id), contains('open-my-laptop'));
    },
  );

  test('deleting removes lesson phrases but keeps ones still in use', () async {
    final a = (await sample('a'))
        .setSelected('open-my-laptop', true)
        .setSelected('drink-a-cup-of-tea', true);
    final b = (await sample('b')).setSelected('drink-a-cup-of-tea', true);
    await repository.saveLesson(a);
    await repository.saveLesson(b);

    final image = await repository.deleteLesson(a.id);
    expect(image, 'stored/a.jpg');
    var data = await repository.load();
    expect(data.lessons.map((l) => l.id), [b.id]);
    // Lesson b also chose this phrase, so it stays...
    expect(data.find('drink-a-cup-of-tea'), isNotNull);
    // ...but a phrase only lesson a used is gone.
    expect(data.find('open-my-laptop'), isNull);

    await repository.deleteLesson(b.id);
    data = await repository.load();
    expect(data.lessons, isEmpty);
    expect(data.find('drink-a-cup-of-tea'), isNull);
    // Sample phrases that shipped with the app are never removed.
    expect(data.find('at-my-desk'), isNotNull);
    expect(await repository.deleteLesson('missing'), isNull);
  });

  test('deleting keeps the widget selection valid', () async {
    await repository.setSaved('at-my-desk', false);
    await repository.setSaved('use-my-laptop', false);
    await repository.setSaved('a-cup-of-tea', false);
    final lesson = (await sample('w')).setSelected('open-my-laptop', true);
    await repository.saveLesson(lesson);
    await repository.selectForWidget('open-my-laptop');
    await repository.deleteLesson(lesson.id);
    final data = await repository.load();
    final preferred = data.preferredId;
    expect(preferred == null || data.find(preferred)?.saved == true, isTrue);
  });

  test('upgrading a version 1 database keeps its data', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''
          CREATE TABLE phrases (
            id TEXT PRIMARY KEY, english TEXT NOT NULL, meaning TEXT NOT NULL,
            ipa TEXT NOT NULL, context TEXT NOT NULL,
            saved INTEGER NOT NULL DEFAULT 1, position INTEGER NOT NULL)
        ''');
        raw.execute('''
          CREATE TABLE preferences (
            id INTEGER PRIMARY KEY, slow_speech INTEGER NOT NULL DEFAULT 0,
            preferred_id TEXT, selected_at INTEGER NOT NULL)
        ''');
        raw.execute(
          "INSERT INTO phrases VALUES ('at-my-desk','at my desk','m','/i/','c',0,0)",
        );
        raw.execute("INSERT INTO preferences VALUES (1, 1, 'at-my-desk', 5)");
        raw.execute('PRAGMA user_version = 1');
      },
    );
    final old = StudyDatabase(executor);
    addTearDown(old.close);
    final upgraded = StudyRepository(old);
    final data = await upgraded.load();
    expect(data.find('at-my-desk')!.saved, isFalse);
    expect(data.slowSpeech, isTrue);
    expect(data.lessons, isEmpty);
    await upgraded.saveLesson(await sample('after-upgrade'));
    expect((await upgraded.load()).lessons, hasLength(1));
    final version = await old
        .customSelect('PRAGMA user_version')
        .map((r) => r.read<int>('user_version'))
        .getSingle();
    expect(version, 2);
  });
}
