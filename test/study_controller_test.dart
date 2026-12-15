import 'package:drift/native.dart';
import 'package:easy_languages/data/study_repository.dart';
import 'package:easy_languages/state/study_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test(
    'widget failure does not turn a successful local save into a rollback',
    () async {
      final database = StudyDatabase(NativeDatabase.memory());
      final repository = StudyRepository(database);
      final widget = FakeWidgetService();
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          widgetServiceProvider.overrideWithValue(widget),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await database.close();
      });
      await container.read(studyProvider.future);
      widget.fail = true;
      await container
          .read(studyProvider.notifier)
          .setSaved('at-my-desk', false);
      final state = container.read(studyProvider).requireValue;
      expect(state.data.find('at-my-desk')!.saved, isFalse);
      expect((await repository.load()).find('at-my-desk')!.saved, isFalse);
      expect(state.error, isNull);
      expect(state.widgetError, isNotNull);
      widget.fail = false;
      await container.read(studyProvider.notifier).refreshWidget();
      expect(container.read(studyProvider).requireValue.widgetError, isNull);
      expect(widget.published!.savedPhrases, hasLength(2));
    },
  );

  test(
    'failed local write does not report changed data or publish it',
    () async {
      final database = StudyDatabase(NativeDatabase.memory());
      final widget = FakeWidgetService();
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(StudyRepository(database)),
          widgetServiceProvider.overrideWithValue(widget),
        ],
      );
      addTearDown(container.dispose);
      await container.read(studyProvider.future);
      final oldSnapshot = widget.published;
      await database.close();
      await container
          .read(studyProvider.notifier)
          .setSaved('at-my-desk', false);
      final state = container.read(studyProvider).requireValue;
      expect(state.data.find('at-my-desk')!.saved, isTrue);
      expect(state.error, isNotNull);
      expect(widget.published, same(oldSnapshot));
    },
  );
}
