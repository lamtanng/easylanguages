import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:easy_languages/data/study_repository.dart';
import 'package:easy_languages/domain/phrase.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Dart publishes the exact fixture consumed by the native Swift checks',
    () async {
      final database = StudyDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final data = await StudyRepository(database).load();
      final expected = jsonDecode(
        await File('test/fixtures/widget_snapshot.json').readAsString(),
      );
      final snapshot = StudyData(
        phrases: data.phrases,
        slowSpeech: false,
        preferredId: 'use-my-laptop',
        selectionTime: DateTime.fromMillisecondsSinceEpoch(1794888000000),
      );
      expect(snapshot.toWidgetJson(), expected);
    },
  );
}
