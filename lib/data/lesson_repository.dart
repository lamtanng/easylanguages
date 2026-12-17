import 'package:drift/drift.dart';

import '../domain/lesson.dart';
import 'study_repository.dart';

const lessonTableStatements = <String>[
  '''
  CREATE TABLE lessons (
    id TEXT PRIMARY KEY,
    request_id TEXT NOT NULL UNIQUE,
    image_path TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    paragraph TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE lesson_objects (
    lesson_id TEXT NOT NULL,
    id TEXT NOT NULL,
    word TEXT NOT NULL,
    meaning TEXT NOT NULL,
    ipa TEXT NOT NULL,
    box_left REAL NOT NULL,
    box_top REAL NOT NULL,
    box_width REAL NOT NULL,
    box_height REAL NOT NULL,
    point_x REAL,
    point_y REAL,
    position INTEGER NOT NULL,
    PRIMARY KEY (lesson_id, id)
  )
  ''',
  '''
  CREATE TABLE lesson_phrases (
    lesson_id TEXT NOT NULL,
    object_id TEXT NOT NULL,
    id TEXT NOT NULL,
    english TEXT NOT NULL,
    meaning TEXT NOT NULL,
    ipa TEXT NOT NULL,
    focus INTEGER NOT NULL CHECK(focus IN (0, 1)),
    selected INTEGER NOT NULL CHECK(selected IN (0, 1)),
    position INTEGER NOT NULL,
    PRIMARY KEY (lesson_id, id)
  )
  ''',
];

NormPoint? _readPoint(QueryRow row) {
  final x = row.readNullable<double>('point_x');
  final y = row.readNullable<double>('point_y');
  return x == null || y == null ? null : NormPoint(x, y);
}

/// Lesson persistence. Every write is one transaction, so a failure never
/// leaves a half-saved lesson or reports success.
extension LessonStorage on StudyRepository {
  Future<List<Lesson>> loadLessons() async {
    final db = database;
    final lessonRows = await db
        .customSelect('SELECT * FROM lessons ORDER BY created_at DESC')
        .get();
    final objectRows = await db
        .customSelect('SELECT * FROM lesson_objects ORDER BY position')
        .get();
    final phraseRows = await db
        .customSelect('SELECT * FROM lesson_phrases ORDER BY position')
        .get();
    return [
      for (final row in lessonRows)
        () {
          final lessonId = row.read<String>('id');
          return Lesson(
            id: lessonId,
            requestId: row.read<String>('request_id'),
            imagePath: row.read<String>('image_path'),
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              row.read<int>('created_at'),
            ),
            paragraph: LessonParagraph.fromJsonString(
              row.read<String>('paragraph'),
            ),
            objects: [
              for (final o in objectRows.where(
                (o) => o.read<String>('lesson_id') == lessonId,
              ))
                LessonObject(
                  id: o.read<String>('id'),
                  word: o.read<String>('word'),
                  wordMeaning: o.read<String>('meaning'),
                  wordIpa: o.read<String>('ipa'),
                  box: NormBox(
                    o.read<double>('box_left'),
                    o.read<double>('box_top'),
                    o.read<double>('box_width'),
                    o.read<double>('box_height'),
                  ),
                  point: _readPoint(o),
                  phrases: [
                    for (final p in phraseRows.where(
                      (p) =>
                          p.read<String>('lesson_id') == lessonId &&
                          p.read<String>('object_id') == o.read<String>('id'),
                    ))
                      LessonPhrase(
                        id: p.read<String>('id'),
                        english: p.read<String>('english'),
                        meaning: p.read<String>('meaning'),
                        ipa: p.read<String>('ipa'),
                        focus: p.read<int>('focus') == 1,
                        selected: p.read<int>('selected') == 1,
                      ),
                  ],
                ),
            ],
          );
        }(),
    ];
  }

  /// Saves a complete lesson and returns its id. Calling it again with the
  /// same `requestId` returns the existing lesson instead of a duplicate.
  /// Throws [InvalidLessonException] for stale or invalid lessons.
  Future<String> saveLesson(Lesson lesson) {
    if (lesson.stale) {
      throw const InvalidLessonException([
        'Đoạn văn chưa khớp với các đồ vật còn lại.',
      ]);
    }
    validateLesson(lesson);
    return database.transaction(() async {
      final existing = await database
          .customSelect(
            'SELECT id FROM lessons WHERE request_id = ?',
            variables: [Variable(lesson.requestId)],
          )
          .getSingleOrNull();
      if (existing != null) return existing.read<String>('id');

      await database.customStatement(
        'INSERT INTO lessons (id, request_id, image_path, created_at, paragraph) '
        'VALUES (?, ?, ?, ?, ?)',
        [
          lesson.id,
          lesson.requestId,
          lesson.imagePath,
          lesson.createdAt.millisecondsSinceEpoch,
          lesson.paragraph.toJsonString(),
        ],
      );
      var objectPosition = 0;
      for (final object in lesson.retainedObjects) {
        await database.customStatement(
          'INSERT INTO lesson_objects (lesson_id, id, word, meaning, ipa, '
          'box_left, box_top, box_width, box_height, point_x, point_y, position) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            lesson.id,
            object.id,
            object.word,
            object.wordMeaning,
            object.wordIpa,
            object.box.left,
            object.box.top,
            object.box.width,
            object.box.height,
            object.point?.x,
            object.point?.y,
            objectPosition++,
          ],
        );
        var phrasePosition = 0;
        for (final phrase in object.phrases) {
          await database.customStatement(
            'INSERT INTO lesson_phrases (lesson_id, object_id, id, english, '
            'meaning, ipa, focus, selected, position) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
              lesson.id,
              object.id,
              phrase.id,
              phrase.english,
              phrase.meaning,
              phrase.ipa,
              phrase.focus ? 1 : 0,
              phrase.selected ? 1 : 0,
              phrasePosition++,
            ],
          );
          if (phrase.selected) {
            // A phrase learned from several lessons is one library entry.
            await database.customStatement(
              'INSERT INTO phrases (id, english, meaning, ipa, context, saved, '
              'position, origin) VALUES (?, ?, ?, ?, ?, 1, '
              '(SELECT COALESCE(MAX(position), -1) + 1 FROM phrases), \'lesson\') '
              'ON CONFLICT(id) DO UPDATE SET saved = 1',
              [
                phrase.id,
                phrase.english,
                phrase.meaning,
                phrase.ipa,
                _capitalize(object.word),
              ],
            );
          }
        }
      }
      await _repairPreferred();
      return lesson.id;
    });
  }

  /// Removes a lesson and the library phrases only it was using. Returns the
  /// stored image path when the caller should delete the file, else null.
  Future<String?> deleteLesson(
    String lessonId,
  ) => database.transaction(() async {
    final lesson = await database
        .customSelect(
          'SELECT image_path FROM lessons WHERE id = ?',
          variables: [Variable(lessonId)],
        )
        .getSingleOrNull();
    if (lesson == null) return null;
    final own = await database
        .customSelect(
          'SELECT id FROM lesson_phrases WHERE lesson_id = ? AND selected = 1',
          variables: [Variable(lessonId)],
        )
        .get();
    for (final table in const ['lesson_phrases', 'lesson_objects', 'lessons']) {
      final column = table == 'lessons' ? 'id' : 'lesson_id';
      await database.customStatement('DELETE FROM $table WHERE $column = ?', [
        lessonId,
      ]);
    }
    for (final row in own) {
      final id = row.read<String>('id');
      final used = await database
          .customSelect(
            'SELECT 1 FROM lesson_phrases WHERE id = ? AND selected = 1 LIMIT 1',
            variables: [Variable(id)],
          )
          .getSingleOrNull();
      if (used == null) {
        // Sample phrases that shipped with the app are left untouched.
        await database.customStatement(
          'DELETE FROM phrases WHERE id = ? AND origin = \'lesson\'',
          [id],
        );
      }
    }
    await _repairPreferred();
    return lesson.read<String>('image_path');
  });

  Future<void> _repairPreferred() => database.customStatement(
    '''
    UPDATE preferences
    SET preferred_id = (SELECT id FROM phrases WHERE saved = 1 ORDER BY position LIMIT 1),
        selected_at = ?
    WHERE preferred_id IS NULL
      OR preferred_id NOT IN (SELECT id FROM phrases WHERE saved = 1)
    ''',
    [DateTime.now().millisecondsSinceEpoch],
  );
}

String _capitalize(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
