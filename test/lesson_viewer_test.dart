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

  double sheetHeight(WidgetTester tester) =>
      tester.getSize(find.byKey(const Key('lesson-sheet'))).height;

  testWidgets('opens on the first object with both of its phrases', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [
        ('desk', 0.3, 0.3),
        ('lamp', 0.6, 0.4),
        ('cup', 0.5, 0.7),
      ]),
    );
    expect(find.text('use the desk'), findsOneWidget);
    expect(find.text('move the desk'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    // Every object has its tag on the photo.
    for (final word in ['desk', 'lamp', 'cup']) {
      expect(tag(word), findsOneWidget);
    }
  });

  testWidgets('tapping a tag on the photo opens that object', (tester) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [
        ('desk', 0.3, 0.3),
        ('lamp', 0.6, 0.4),
        ('cup', 0.5, 0.7),
      ]),
    );
    await tester.tap(tag('cup'));
    await tester.pumpAndSettle();
    expect(find.text('use the cup'), findsOneWidget);
    expect(find.text('use the desk'), findsNothing);
    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('swiping moves between objects and the photo follows', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [
        ('desk', 0.3, 0.3),
        ('lamp', 0.6, 0.4),
        ('cup', 0.5, 0.7),
      ]),
    );
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('use the lamp'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    // The chosen tag is the one that stays when only it is shown.
    await tester.tap(find.byTooltip('Nhãn: tất cả'));
    await tester.pumpAndSettle();
    expect(tag('lamp'), findsOneWidget);
    expect(tag('desk'), findsNothing);
    await tester.drag(find.byType(PageView), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(tag('desk'), findsOneWidget);
    expect(tag('lamp'), findsNothing);
    // At the first object the previous arrow does nothing; the next one works.
    await tester.tap(find.byTooltip('Đồ vật trước'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Đồ vật tiếp theo'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('the tag button goes all tags, chosen only, none', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [
        ('desk', 0.3, 0.3),
        ('lamp', 0.6, 0.4),
        ('cup', 0.5, 0.7),
      ]),
    );
    expect(tag('lamp'), findsOneWidget);
    await tester.tap(find.byTooltip('Nhãn: tất cả'));
    await tester.pumpAndSettle();
    expect(tag('desk'), findsOneWidget);
    expect(tag('lamp'), findsNothing);
    await tester.tap(find.byTooltip('Nhãn: đang chọn'));
    await tester.pumpAndSettle();
    expect(tag('desk'), findsNothing);
    await tester.tap(find.byTooltip('Nhãn: ẩn'));
    await tester.pumpAndSettle();
    expect(tag('lamp'), findsOneWidget);
  });

  testWidgets('with more than five objects only the chosen tag shows', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [
        for (var i = 0; i < 7; i++)
          ('thing$i', 0.1 + i * 0.12, 0.2 + (i % 3) * 0.1),
      ]),
    );
    expect(tag('thing0'), findsOneWidget);
    expect(tag('thing3'), findsNothing);
  });

  testWidgets('the paragraph tab opens the object of a tapped phrase', (
    tester,
  ) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [
        ('desk', 0.3, 0.3),
        ('lamp', 0.6, 0.4),
        ('cup', 0.5, 0.7),
      ]),
    );
    final peek = sheetHeight(tester);
    await tester.tap(find.text('Đoạn văn'));
    await tester.pumpAndSettle();
    // The sheet grows to give the text room, and the photo steps back.
    expect(sheetHeight(tester), greaterThan(peek + 100));
    expect(
      find.textContaining('I use the lamp', findRichText: true),
      findsOneWidget,
    );
    await tester.tapOnText(find.textRange.ofSubstring('use the lamp'));
    await tester.pumpAndSettle();
    // Back on the phrases, at the lamp.
    expect(sheetHeight(tester), peek);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('move the lamp'), findsOneWidget);
  });

  testWidgets('the handle opens and closes the sheet', (tester) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [('desk', 0.3, 0.3), ('lamp', 0.6, 0.4)]),
    );
    final peek = sheetHeight(tester);
    await tester.drag(
      find.byKey(const Key('sheet-handle')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    final open = sheetHeight(tester);
    expect(open, greaterThan(peek + 100));
    await tester.drag(
      find.byKey(const Key('sheet-handle')),
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), peek);
    await tester.tap(find.byKey(const Key('sheet-handle')));
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), open);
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
    await tester.tap(find.byTooltip('Đồ vật tiếp theo'));
    await tester.pumpAndSettle();
    expect(photoTop(), lessThan(before - 20));
    // And back down for an object that is not covered.
    await tester.tap(find.byTooltip('Đồ vật trước'));
    await tester.pumpAndSettle();
    expect(photoTop(), before);
  });

  testWidgets('a saved lesson is read only', (tester) async {
    final photo = await makePhoto(tester, 400, 500);
    await pumpViewer(
      tester,
      lessonOf(photo, [('desk', 0.3, 0.3), ('lamp', 0.6, 0.4)]),
    );
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Bỏ đồ vật này'), findsNothing);
    expect(find.textContaining('Lưu'), findsNothing);
    expect(find.byTooltip('Chọn ảnh khác'), findsNothing);
  });

  testWidgets('a lesson with a missing photo still shows its phrases', (
    tester,
  ) async {
    await pumpViewer(
      tester,
      lessonOf('/no/such/photo.jpg', [('desk', 0.3, 0.3), ('lamp', 0.6, 0.4)]),
    );
    expect(find.text('use the desk'), findsOneWidget);
    await tester.tap(find.byTooltip('Đồ vật tiếp theo'));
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
    await tester.tap(find.text('Tạo bài từ ảnh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bắt đầu học'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Cụm tiếp theo'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Xem đoạn văn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cụm từ'));
    await tester.pumpAndSettle();
    expect(find.text('Lưu · 3'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    // The button sits below the phrases: scroll the page to it.
    await tester.drag(find.text('at my desk'), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ đồ vật này'));
    await tester.pumpAndSettle();
    // Two objects left, the paragraph no longer matches: rebuilding comes first.
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('Tạo lại'), findsOneWidget);
    expect(find.textContaining('Lưu ·'), findsNothing);

    await tester.tap(find.text('Tạo lại'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo lại'), findsNothing);
    expect(find.textContaining('Lưu ·'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
