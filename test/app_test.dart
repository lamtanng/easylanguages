import 'package:drift/native.dart';
import 'package:easy_languages/app.dart';
import 'package:easy_languages/data/study_repository.dart';
import 'package:easy_languages/state/study_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('cold widget launch opens the linked phrase', (tester) async {
    final database = StudyDatabase(NativeDatabase.memory());
    final widget = FakeWidgetService()
      ..initial = Uri.parse('easylanguages://phrase/a-cup-of-tea?homeWidget=1');
    final speech = FakeSpeechService();
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(StudyRepository(database)),
        widgetServiceProvider.overrideWithValue(widget),
        speechServiceProvider.overrideWithValue(speech),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.close();
    });
    await tester.runAsync(() => container.read(studyProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const EasyLanguagesApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cụm của bạn'), findsOneWidget);
    expect(find.text('a cup of tea'), findsOneWidget);
    expect(find.text('at my desk'), findsNothing);
    await tester.tap(find.text('Nghe phát âm'));
    await tester.pumpAndSettle();
    expect(speech.spoken, 'a cup of tea');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'removed widget source shows a useful fallback at large text size',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final database = StudyDatabase(NativeDatabase.memory());
      final repository = StudyRepository(database);
      final widget = FakeWidgetService()
        ..initial = Uri.parse('easylanguages://phrase/at-my-desk?homeWidget=1');
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          widgetServiceProvider.overrideWithValue(widget),
          speechServiceProvider.overrideWithValue(FakeSpeechService()),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await database.close();
      });
      await tester.runAsync(() async {
        await repository.load();
        await repository.setSaved('at-my-desk', false);
        await container.read(studyProvider.future);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const EasyLanguagesApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cụm này không còn trong bộ đã lưu.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Về các cụm của bạn'));
      await tester.tap(find.text('Về các cụm của bạn'));
      await tester.pumpAndSettle();
      expect(find.text('Góc làm việc'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
