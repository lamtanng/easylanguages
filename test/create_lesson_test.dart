import 'dart:async';

import 'package:drift/native.dart';
import 'package:easy_languages/app.dart';
import 'package:easy_languages/data/study_repository.dart';
import 'package:easy_languages/services/image_service.dart';
import 'package:easy_languages/state/lesson_controller.dart';
import 'package:easy_languages/state/study_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

class Harness {
  Harness() {
    database = StudyDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(StudyRepository(database)),
        widgetServiceProvider.overrideWithValue(widget),
        speechServiceProvider.overrideWithValue(speech),
        imageSourceProvider.overrideWithValue(source),
        imageStoreProvider.overrideWithValue(store),
        lessonGeneratorProvider.overrideWithValue(generator),
      ],
    );
  }

  late final StudyDatabase database;
  late final ProviderContainer container;
  final widget = FakeWidgetService();
  final speech = FakeSpeechService();
  final source = FakeImageSource();
  final store = FakeImageStore();
  final generator = FakeLessonGenerator();

  CreateLessonController get create =>
      container.read(createLessonProvider.notifier);
  CreateState get state => container.read(createLessonProvider);

  Future<void> dispose() async {
    container.dispose();
    await database.close();
  }
}

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  test('picking or cancelling never calls the AI', () async {
    await h.create.pick(PhotoSource.camera);
    expect(h.state.stage, CreateStage.previewing);
    expect(h.state.imagePath, 'photo.jpg');
    h.source.next = const PickCancelled();
    await h.create.pick(PhotoSource.gallery);
    // Cancelling keeps the photo that was already chosen.
    expect(h.state.stage, CreateStage.previewing);
    expect(h.generator.generateCalls, 0);
  });

  test('a refused permission explains it and keeps the other source', () async {
    h.source.next = const PickDenied(PhotoSource.camera);
    await h.create.pick(PhotoSource.camera);
    expect(h.state.stage, CreateStage.idle);
    expect(h.state.permissionDenied, PhotoSource.camera);
    expect(h.state.message, contains('Cài đặt'));
    h.source.next = const PickedPhoto('library.jpg');
    await h.create.pick(PhotoSource.gallery);
    expect(h.state.stage, CreateStage.previewing);
    expect(h.state.permissionDenied, isNull);
    expect(h.state.message, isNull);
  });

  test('an unreadable photo reports a message and does not crash', () async {
    h.source.next = const PickFailed();
    await h.create.pick(PhotoSource.gallery);
    expect(h.state.stage, CreateStage.idle);
    expect(h.state.message, isNotNull);
  });

  test('repeated confirm taps start one generation', () async {
    await h.create.pick(PhotoSource.camera);
    h.generator.gate = Completer<void>();
    final first = h.create.confirm();
    final second = h.create.confirm();
    expect(h.state.stage, CreateStage.generating);
    h.generator.gate!.complete();
    await Future.wait([first, second]);
    expect(h.generator.generateCalls, 1);
    expect(h.state.stage, CreateStage.result);
    expect(h.state.lesson!.requestId, h.state.requestId);
  });

  test('failure keeps the photo and a retry reuses the request id', () async {
    await h.create.pick(PhotoSource.camera);
    final requestId = h.state.requestId;
    h.generator.fail = true;
    await h.create.confirm();
    expect(h.state.stage, CreateStage.failed);
    expect(h.state.imagePath, 'photo.jpg');
    expect(h.state.message, isNotNull);
    h.generator.fail = false;
    await h.create.confirm();
    expect(h.state.stage, CreateStage.result);
    expect(h.state.requestId, requestId);
    expect(h.generator.generateCalls, 2);
  });

  test(
    'removing an object blocks saving until the paragraph is redone',
    () async {
      await h.container.read(studyProvider.future);
      await h.create.pick(PhotoSource.camera);
      await h.create.confirm();
      h.create.removeObject('laptop');
      expect(h.state.lesson!.stale, isTrue);
      await h.create.save();
      expect(h.state.saved, isFalse);
      expect(h.state.message, contains('tạo lại đoạn văn'));
      expect(h.store.stored, isEmpty);

      await h.create.regenerateParagraph();
      expect(h.generator.regenerateCalls, 1);
      expect(h.state.lesson!.stale, isFalse);
      await h.create.save();
      expect(h.state.saved, isTrue);
    },
  );

  test(
    'save stores the photo, the lesson and the chosen phrases once',
    () async {
      await h.container.read(studyProvider.future);
      await h.create.pick(PhotoSource.camera);
      await h.create.confirm();
      h.create.setPhraseSelected('open-my-laptop', true);
      await h.create.save();
      await h.create.save(); // a second tap changes nothing
      expect(h.state.saved, isTrue);
      expect(h.store.stored, hasLength(1));
      final data = h.container.read(studyProvider).requireValue.data;
      expect(data.lessons, hasLength(1));
      expect(data.lessons.single.imagePath, h.store.stored.single);
      expect(data.find('open-my-laptop')!.saved, isTrue);
      expect(
        h.widget.published!.savedPhrases.map((p) => p.id),
        contains('open-my-laptop'),
      );
      // Edits are ignored once saved.
      h.create.removeObject('desk');
      expect(h.state.lesson!.retainedObjects, hasLength(3));
    },
  );

  test('a failed photo copy is not reported as saved', () async {
    await h.container.read(studyProvider.future);
    await h.create.pick(PhotoSource.camera);
    await h.create.confirm();
    h.store.fail = true;
    await h.create.save();
    expect(h.state.saved, isFalse);
    expect(h.state.message, contains('Chưa lưu được'));
    expect(h.container.read(studyProvider).requireValue.data.lessons, isEmpty);
    h.store.fail = false;
    await h.create.save();
    expect(h.state.saved, isTrue);
  });

  test('deleting a lesson removes its photo', () async {
    await h.container.read(studyProvider.future);
    await h.create.pick(PhotoSource.camera);
    await h.create.confirm();
    await h.create.save();
    final id = h.state.savedLessonId!;
    final ok = await h.container.read(studyProvider.notifier).deleteLesson(id);
    expect(ok, isTrue);
    expect(h.store.deleted, h.store.stored);
    expect(h.container.read(studyProvider).requireValue.data.lessons, isEmpty);
  });

  testWidgets('photo to saved lesson to library, end to end', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() => h.container.read(studyProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: const EasyLanguagesApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo bài từ ảnh'));
    await tester.pumpAndSettle();
    // Nothing is sent until the shutter is pressed.
    expect(h.generator.generateCalls, 0);
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    expect(h.generator.generateCalls, 1);

    // The overview lists every object with the phrase to learn for it.
    expect(find.text('Tìm thấy 3 đồ vật · 3 cụm'), findsOneWidget);
    expect(find.text('at my desk'), findsOneWidget);
    expect(find.text('use my laptop'), findsOneWidget);
    await tester.tap(find.text('Bắt đầu học'));
    await tester.pumpAndSettle();

    // One phrase at a time, with a way to hear it.
    expect(find.text('at my desk'), findsOneWidget);
    await tester.tap(find.text('Nghe cụm'));
    await tester.pumpAndSettle();
    expect(h.speech.spoken, 'at my desk');
    await tester.tap(find.text('IPA ▾'));
    await tester.pumpAndSettle();
    expect(find.text('IPA ▾'), findsNothing);
    await tester.tap(find.text('Cụm tiếp theo'));
    await tester.pumpAndSettle();
    expect(find.text('use my laptop'), findsOneWidget);
    await tester.tap(find.text('Cụm tiếp theo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem đoạn văn'));
    await tester.pumpAndSettle();

    // The paragraph is open and saving is one tap away.
    expect(find.text('Lưu · 3'), findsOneWidget);
    await tester.tap(find.text('Cụm từ'));
    await tester.pumpAndSettle();

    // The first object is already open: its phrases are on screen without a tap.
    expect(find.text('at my desk'), findsOneWidget);
    expect(find.text('work at a desk'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    // The focus phrase says it is in the paragraph; the other one does not.
    expect(
      find.textContaining('Có trong đoạn văn', findRichText: true),
      findsOneWidget,
    );

    // Swiping sideways opens the next object and its phrases replace these.
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('use my laptop'), findsOneWidget);
    expect(find.text('at my desk'), findsNothing);
    expect(find.text('2 / 3'), findsOneWidget);

    // The arrows do the same for anyone who cannot swipe.
    await tester.tap(find.byTooltip('Đồ vật trước'));
    await tester.pumpAndSettle();
    expect(find.text('at my desk'), findsOneWidget);
    await tester.tap(find.byTooltip('Đồ vật tiếp theo'));
    await tester.pumpAndSettle();
    expect(find.text('use my laptop'), findsOneWidget);
    await tester.tap(find.byTooltip('Đồ vật trước'));
    await tester.pumpAndSettle();

    // Tapping a whole phrase card plays it, as the listen button does.
    await tester.tap(find.text('work at a desk'));
    await tester.pumpAndSettle();
    expect(h.speech.spoken, 'work at a desk');
    await tester.tap(find.byTooltip('Nghe cụm: at my desk'));
    await tester.pumpAndSettle();
    expect(h.speech.spoken, 'at my desk');

    await tester.ensureVisible(find.text('Lưu · 3'));
    await tester.tap(find.text('Lưu · 3'));
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu'), findsOneWidget);

    await tester.ensureVisible(find.text('Xem trong thư viện'));
    await tester.tap(find.text('Xem trong thư viện'));
    await tester.pumpAndSettle();
    expect(find.text('Bài học của bạn'), findsOneWidget);
    expect(find.textContaining('desk, laptop, cup'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
