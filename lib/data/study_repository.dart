import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/phrase.dart';
import 'lesson_repository.dart';

// Explicit SQL keeps this small prototype free of generated source files.
// Drift still provides connections, transactions and versioned migrations.
class StudyDatabase extends GeneratedDatabase {
  StudyDatabase(super.executor);

  factory StudyDatabase.onDevice() => StudyDatabase(
    LazyDatabase(() async {
      final directory = await getApplicationSupportDirectory();
      return NativeDatabase.createInBackground(
        File(path.join(directory.path, 'phrases.sqlite')),
      );
    }),
  );

  @override
  int get schemaVersion => 3;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement('''
        CREATE TABLE phrases (
          id TEXT PRIMARY KEY,
          english TEXT NOT NULL,
          meaning TEXT NOT NULL,
          ipa TEXT NOT NULL,
          context TEXT NOT NULL,
          saved INTEGER NOT NULL DEFAULT 1 CHECK(saved IN (0, 1)),
          position INTEGER NOT NULL,
          origin TEXT NOT NULL DEFAULT 'sample'
        )
      ''');
      await customStatement('''
        CREATE TABLE preferences (
          id INTEGER PRIMARY KEY CHECK(id = 1),
          slow_speech INTEGER NOT NULL DEFAULT 0,
          preferred_id TEXT,
          selected_at INTEGER NOT NULL
        )
      ''');
      const examples = [
        [
          'at-my-desk',
          'at my desk',
          'ở bàn làm việc của tôi',
          '/æt maɪ desk/',
          'Bàn làm việc',
        ],
        [
          'use-my-laptop',
          'use my laptop',
          'sử dụng máy tính xách tay của tôi',
          '/juːz maɪ ˈlæptɑːp/',
          'Máy tính',
        ],
        [
          'a-cup-of-tea',
          'a cup of tea',
          'một tách trà',
          '/ə kʌp əv tiː/',
          'Tách trà',
        ],
      ];
      for (var index = 0; index < examples.length; index++) {
        await customStatement(
          'INSERT INTO phrases (id, english, meaning, ipa, context, position) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [...examples[index], index],
        );
      }
      await customStatement(
        'INSERT INTO preferences (id, preferred_id, selected_at) VALUES (1, ?, ?)',
        ['at-my-desk', DateTime.now().millisecondsSinceEpoch],
      );
      for (final statement in lessonTableStatements) {
        await customStatement(statement);
      }
    },
    onUpgrade: (_, from, to) async {
      if (from < 2) {
        // Keeps every phrase and preference saved by the first prototype.
        await customStatement(
          "ALTER TABLE phrases ADD COLUMN origin TEXT NOT NULL DEFAULT 'sample'",
        );
        for (final statement in lessonTableStatements) {
          await customStatement(statement);
        }
      } else if (from < 3) {
        // Lessons saved before points existed keep their box; the label then
        // points at the box centre.
        await customStatement(
          'ALTER TABLE lesson_objects ADD COLUMN point_x REAL',
        );
        await customStatement(
          'ALTER TABLE lesson_objects ADD COLUMN point_y REAL',
        );
      }
    },
  );
}

class StudyRepository {
  StudyRepository(this.database);
  final StudyDatabase database;

  Future<StudyData> load() => database.transaction(() async {
    final rows = await database
        .customSelect('SELECT * FROM phrases ORDER BY position')
        .get();
    final preferences = await database
        .customSelect('SELECT * FROM preferences WHERE id = 1')
        .getSingle();
    return StudyData(
      phrases: rows
          .map(
            (row) => Phrase(
              id: row.read<String>('id'),
              english: row.read<String>('english'),
              meaning: row.read<String>('meaning'),
              ipa: row.read<String>('ipa'),
              context: row.read<String>('context'),
              saved: row.read<int>('saved') == 1,
            ),
          )
          .toList(),
      slowSpeech: preferences.read<int>('slow_speech') == 1,
      preferredId: preferences.readNullable<String>('preferred_id'),
      selectionTime: DateTime.fromMillisecondsSinceEpoch(
        preferences.read<int>('selected_at'),
      ),
      lessons: await loadLessons(),
    );
  });

  Future<void> setSaved(String id, bool saved) =>
      database.transaction(() async {
        await database.customStatement(
          'UPDATE phrases SET saved = ? WHERE id = ?',
          [saved ? 1 : 0, id],
        );
        // An invalid selection must never survive removal from the study set.
        await database.customStatement(
          '''
      UPDATE preferences
      SET preferred_id = (SELECT id FROM phrases WHERE saved = 1 ORDER BY position LIMIT 1),
          selected_at = ?
      WHERE preferred_id IS NULL
        OR preferred_id NOT IN (SELECT id FROM phrases WHERE saved = 1)
    ''',
          [DateTime.now().millisecondsSinceEpoch],
        );
      });

  Future<void> selectForWidget(String id) => database.transaction(() async {
    final row = await database
        .customSelect(
          'SELECT saved FROM phrases WHERE id = ?',
          variables: [Variable(id)],
        )
        .getSingleOrNull();
    if (row == null || row.read<int>('saved') != 1) {
      throw StateError('Only a saved phrase can be selected.');
    }
    await database.customStatement(
      'UPDATE preferences SET preferred_id = ?, selected_at = ? WHERE id = 1',
      [id, DateTime.now().millisecondsSinceEpoch],
    );
  });

  Future<void> setSlowSpeech(bool value) => database.customStatement(
    'UPDATE preferences SET slow_speech = ? WHERE id = 1',
    [value ? 1 : 0],
  );
}
