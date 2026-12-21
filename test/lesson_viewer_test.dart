import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_languages/app.dart';
import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/services/backend_client.dart';
import 'package:easy_languages/ui/lesson_viewer.dart';
import 'package:easy_languages/ui/point_labels.dart';
import 'package:easy_languages/state/study_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'create_lesson_test.dart' show Harness;

Map<String, Object?> phrase(String english, String meaning, bool focus) => {
  'id': english.replaceAll(' ', '-'),
  'english': english,
  'meaning': meaning,
  'ipa': '/$english/',
  'focus': focus,
};

Map<String, Object?> object(String word, double x, double y) => {
  'id': word,
  'word': word,
  'wordMeaning': 'nghĩa của $word',
  'wordIpa': '/$word/',
  'point': {'x': x, 'y': y},
  'box': {'left': 0.0, 'top': 0.0, 'width': 0.1, 'height': 0.1},
  'phrases': [
    phrase('use the $word', 'dùng $word', true),
    phrase('move the $word', 'chuyển $word', false),
  ],
};

/// A lesson with the given objects; its paragraph holds every focus phrase.
Lesson lessonOf(
  String image,
  List<(String, double, double)> things,
) => lessonFromServerJson(
  {
    'objects': [for (final (w, x, y) in things) object(w, x, y)],
    'paragraph': {
      'sentences': [
        {
          'english':
              '${[for (final (w, _, _) in things) 'I use the $w'].join('. ')}.',
          'vietnamese': 'Tôi dùng các đồ vật.',
          'ipa': '/aɪ/',
        },
      ],
    },
  },
  requestId: 'viewer',
  imagePath: image,
  createdAt: DateTime.utc(2026),
);

/// Draws a w x h picture to a PNG file, so the viewer has a real photo.
Future<String> makePhoto(WidgetTester tester, int w, int h) async {
  final path = '${Directory.systemTemp.path}/viewer_test_${w}x$h.png';
  await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..color = const Color(0xFF446655),
    );
    final image = await recorder.endRecording().toImage(w, h);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
    // Decode it once, so the viewer finds it in the image cache.
    final done = Completer<void>();
    final stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener((_, _) {
      if (!done.isCompleted) done.complete();
      stream.removeListener(listener);
    });
    stream.addListener(listener);
    await done.future;
  });
  return path;
}

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  /// A phone-sized screen.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(393 * 2, 852 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpViewer(
    WidgetTester tester,
    Lesson lesson, {
    bool editable = false,
  }) async {
    phone(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: MaterialApp(
          home: Scaffold(
            body: LessonViewer(
              lesson: lesson,
              editable: editable,
              onBack: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tag(String word) =>
      find.descendant(of: find.byType(PointLabels), matching: find.text(word));

  final sheet = find.byKey(const Key('lesson-sheet'));

  final three = [('desk', 0.3, 0.3), ('lamp', 0.6, 0.4), ('cup', 0.5, 0.7)];

  testWidgets('a tap beside the words closes the sheet; the photo zooms', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    // Bare photo, no word under it.
    await tester.tapAt(const Offset(385, 300));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    final zoom = tester.widget<InteractiveViewer>(
      find.byKey(const Key('photo-zoom')),
    );
    expect(zoom.maxScale, greaterThan(1));
    expect(zoom.minScale, 1);
  });

  testWidgets('opens on the photo alone: a name on every object, no sheet', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    expect(sheet, findsNothing);
    expect(find.text('Chạm một từ để học'), findsNothing);
    for (final word in ['desk', 'lamp', 'cup']) {
      expect(tag(word), findsOneWidget);
    }
    // Nothing forces an order: no start button, no progress.
    expect(find.text('Bắt đầu học'), findsNothing);
  });

  testWidgets('the main phrases are fetched before anything is tapped', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    expect(h.speech.prefetched, [
      'use the desk',
      'use the lamp',
      'use the cup',
      'desk',
      'lamp',
      'cup',
    ]);
    await tester.tap(find.text('Đoạn văn'));
    await tester.pumpAndSettle();
    expect(h.speech.prefetched.last, startsWith('I use the desk'));
  });

  testWidgets('tapping a name opens its phrase with the three buttons', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('cup'));
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(find.text('use the cup'), findsOneWidget);
    expect(find.text('/use the cup/'), findsOneWidget);
    expect(find.text('dùng cup'), findsOneWidget);
    expect(find.text('Nghe mẫu'), findsOneWidget);
    expect(find.text('Nói'), findsOneWidget);
    expect(find.text('Bỏ qua'), findsOneWidget);
    // The other phrase of the object is one tap away.
    await tester.tap(find.text('move the cup'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sheet-phrase')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('sheet-phrase'))).data,
      'move the cup',
    );
  });

  testWidgets(
    'another name switches object; the same name or the handle closes',
    (tester) async {
      final photo = await makePhoto(tester, 400, 500);
      await pumpViewer(tester, lessonOf(photo, three));
      await tester.tap(tag('desk'));
      await tester.pumpAndSettle();
      await tester.tap(tag('lamp'));
      await tester.pumpAndSettle();
      expect(find.text('use the lamp'), findsOneWidget);
      expect(find.text('use the desk'), findsNothing);
      await tester.tap(tag('lamp'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      await tester.tap(tag('desk'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sheet-handle')));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    },
  );

  testWidgets('skip goes to the next object and closes after the last', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    expect(find.text('use the lamp'), findsOneWidget);
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    expect(find.text('use the cup'), findsOneWidget);
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
  });

  testWidgets('the word has its sound and a button to hear it', (tester) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('lamp'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('/lamp/ · nghĩa của lamp', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('word-button')));
    await tester.pumpAndSettle();
    expect(h.speech.spoken, 'lamp');
  });

  testWidgets('hear plays the phrase in the model voice', (tester) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hear-button')));
    await tester.pumpAndSettle();
    expect(h.speech.spoken, 'use the desk');
  });

  testWidgets('say records, stops, then offers both voices and Next', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mic-button')));
    await tester.pumpAndSettle();
    expect(h.recorder.recording, isTrue);
    expect(find.text('Dừng'), findsOneWidget);
    // Skipping or hearing the model is off while recording.
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    expect(find.text('use the desk'), findsOneWidget);
    await tester.tap(find.byKey(const Key('mic-button')));
    await tester.pumpAndSettle();
    expect(h.recorder.recording, isFalse);
    expect(find.text('Nói lại'), findsOneWidget);
    expect(find.text('Tiếp'), findsOneWidget);
    await tester.tap(find.text('Giọng của bạn'));
    await tester.pumpAndSettle();
    expect(h.recorder.played, 'my_voice.m4a');
    await tester.tap(find.text('Tiếp'));
    await tester.pumpAndSettle();
    // The next object starts clean.
    expect(find.text('use the lamp'), findsOneWidget);
    expect(find.text('Nói'), findsOneWidget);
    expect(find.text('Giọng của bạn'), findsNothing);
  });

  testWidgets('a refused microphone says how to allow it', (tester) async {
    h.recorder.allowed = false;
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mic-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('cho phép dùng micro'), findsOneWidget);
    expect(find.text('Nói'), findsOneWidget);
  });

  testWidgets('the paragraph is its own screen and a bold phrase goes back', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, three));
    await tester.tap(find.text('Đoạn văn'));
    await tester.pumpAndSettle();
    expect(find.text('Đoạn văn của bạn'), findsOneWidget);
    expect(
      find.textContaining('I use the lamp', findRichText: true),
      findsOneWidget,
    );
    // Bilingual and Vietnamese views.
    await tester.tap(find.text('Song ngữ'));
    await tester.pumpAndSettle();
    expect(find.text('/aɪ/'), findsOneWidget);
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();
    expect(find.text('Tôi dùng các đồ vật.'), findsOneWidget);
    await tester.tap(find.text('Tiếng Anh'));
    await tester.pumpAndSettle();
    // Listening to all of it speaks the whole paragraph.
    await tester.tap(find.byKey(const Key('listen-paragraph')));
    await tester.pumpAndSettle();
    expect(h.speech.spoken, startsWith('I use the desk'));
    // Tapping a marked phrase returns to the photo, at that object.
    await tester.tapOnText(find.textRange.ofSubstring('use the lamp'));
    await tester.pumpAndSettle();
    expect(find.text('Đoạn văn của bạn'), findsNothing);
    expect(find.text('use the lamp'), findsOneWidget);
    // The way to the paragraph is only on the bare photo, not over the sheet.
    expect(find.text('Đoạn văn'), findsNothing);
    await tester.tap(find.byKey(const Key('sheet-handle')));
    await tester.pumpAndSettle();
    // And the back arrow closes the paragraph without opening anything.
    await tester.tap(find.text('Đoạn văn'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quay lại ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Đoạn văn của bạn'), findsNothing);
  });

  testWidgets('the photo moves up when the sheet would cover the chosen dot', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [('desk', 0.5, 0.2), ('rug', 0.5, 0.95)]),
    );
    double photoTop() =>
        tester.widget<AnimatedPositioned>(find.byType(AnimatedPositioned)).top!;
    final before = photoTop();
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    final withSheet = photoTop();
    // The rug is low in the photo, under the sheet: Skip brings it into view.
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    expect(photoTop(), lessThan(withSheet - 20));
    // Closed, the photo is centred again.
    await tester.tap(find.byKey(const Key('sheet-handle')));
    await tester.pumpAndSettle();
    expect(photoTop(), before);
  });

  testWidgets('a saved lesson is read only', (tester) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(tester, lessonOf(photo, [('desk', 0.3, 0.3)]));
    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bỏ đồ vật này'), findsNothing);
    expect(find.textContaining('Lưu'), findsNothing);
    expect(find.byTooltip('Chọn ảnh khác'), findsNothing);
  });

  testWidgets('a lesson with a missing photo still shows its names', (
    tester,
  ) async {
    await pumpViewer(
      tester,
      lessonOf('/no/such/photo.jpg', [('desk', 0.3, 0.3), ('lamp', 0.6, 0.4)]),
    );
    // Let the missing photo fail to load, as it does on a device.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    await tester.tap(tag('lamp'));
    await tester.pumpAndSettle();
    expect(find.text('use the lamp'), findsOneWidget);
  });

  testWidgets('removing an object asks to rebuild the paragraph before saving', (
    tester,
  ) async {
    phone(tester);
    await tester.runAsync(() => h.container.read(studyProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: const EasyLanguagesApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    // Let the missing test photo fail to load, as it does on a device.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lưu · 3'), findsOneWidget);

    await tester.tap(tag('desk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bỏ đồ vật này'));
    await tester.pumpAndSettle();
    // Two objects left, the paragraph no longer matches: rebuilding comes first.
    expect(sheet, findsNothing);
    expect(find.text('Tạo lại'), findsOneWidget);
    expect(find.textContaining('Lưu ·'), findsNothing);

    await tester.tap(find.text('Tạo lại'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo lại'), findsNothing);
    expect(find.textContaining('Lưu ·'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('saving from the paragraph screen shows the way on', (
    tester,
  ) async {
    phone(tester);
    await tester.runAsync(() => h.container.read(studyProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: const EasyLanguagesApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đoạn văn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu vào thư viện'));
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu'), findsOneWidget);
    expect(find.text('Xem trong thư viện'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
