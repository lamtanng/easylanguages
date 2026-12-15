import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:easy_languages/data/study_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'saved state, selection and speed survive a real database reopen',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'phrase-repository-',
      );
      final file = File('${folder.path}/study.sqlite');
      final first = StudyDatabase(NativeDatabase(file));
      final repository = StudyRepository(first);
      final initial = await repository.load();
      expect(initial.phrases, hasLength(3));
      await repository.setSaved('at-my-desk', false);
      await repository.selectForWidget('a-cup-of-tea');
      await repository.setSlowSpeech(true);
      await first.close();

      final reopened = StudyDatabase(NativeDatabase(file));
      try {
        final loaded = await StudyRepository(reopened).load();
        expect(loaded.find('at-my-desk')!.saved, isFalse);
        expect(loaded.preferredId, 'a-cup-of-tea');
        expect(loaded.slowSpeech, isTrue);
        expect(loaded.phrases, hasLength(3));
        final snapshot = jsonDecode(jsonEncode(loaded.toWidgetJson())) as Map;
        expect((snapshot['phrases'] as List).map((p) => p['id']), [
          'use-my-laptop',
          'a-cup-of-tea',
        ]);
      } finally {
        await reopened.close();
        await folder.delete(recursive: true);
      }
    },
  );

  test(
    'removing selected phrase repairs selection; empty set stays empty',
    () async {
      final database = StudyDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repository = StudyRepository(database);
      await repository.load();
      await repository.setSaved('at-my-desk', false);
      expect((await repository.load()).preferredId, 'use-my-laptop');
      await repository.setSaved('use-my-laptop', false);
      await repository.setSaved('a-cup-of-tea', false);
      final empty = await repository.load();
      expect(empty.savedPhrases, isEmpty);
      expect(empty.preferredId, isNull);
      expect(empty.toWidgetJson()['phrases'], isEmpty);
      await expectLater(
        repository.selectForWidget('at-my-desk'),
        throwsStateError,
      );
      await repository.setSaved('a-cup-of-tea', true);
      expect((await repository.load()).preferredId, 'a-cup-of-tea');
    },
  );
}
