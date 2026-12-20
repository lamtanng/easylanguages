import 'dart:async';

import 'package:easy_languages/app.dart';
import 'package:easy_languages/services/image_service.dart';
import 'package:easy_languages/state/study_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'create_lesson_test.dart' show Harness;

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  Future<void> openCreate(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393 * 2, 852 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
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
  }

  testWidgets('a cancelled camera costs nothing and stays on the shutter', (
    tester,
  ) async {
    h.source.next = const PickCancelled();
    await openCreate(tester);
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    expect(h.source.calls, 1);
    expect(h.generator.generateCalls, 0);
    expect(find.byKey(const Key('shutter')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the wait shows what is happening and ends with the answer', (
    tester,
  ) async {
    h.generator.gate = Completer<void>();
    await openCreate(tester);
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Đang phân tích ảnh của bạn…'), findsOneWidget);
    expect(find.text('Đang tìm đồ vật'), findsOneWidget);
    // Time moves the steps on while the server is still working.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Đang chọn cụm từ hay dùng'), findsOneWidget);
    h.generator.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Tìm thấy 3 đồ vật · 3 cụm'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a row of the overview starts learning at that object', (
    tester,
  ) async {
    await openCreate(tester);
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('use my laptop'));
    await tester.pumpAndSettle();
    // Learning opened on the second object: its phrase is large, and the
    // button to go back one step is there.
    expect(find.text('Nghe cụm'), findsOneWidget);
    expect(find.byTooltip('Cụm trước'), findsOneWidget);
    // Closing returns to the overview instead of leaving the lesson.
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Tìm thấy 3 đồ vật · 3 cụm'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a wrong object can be dropped from the overview', (
    tester,
  ) async {
    await openCreate(tester);
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bỏ đồ vật: desk'));
    await tester.pumpAndSettle();
    expect(find.text('Tìm thấy 2 đồ vật · 2 cụm'), findsOneWidget);
    expect(find.text('at my desk'), findsNothing);
    expect(h.state.lesson!.stale, isTrue);
    // The last remaining objects cannot be removed down to nothing.
    await tester.tap(find.byTooltip('Bỏ đồ vật: laptop'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bỏ đồ vật: cup'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('going back from the paragraph returns to the overview', (
    tester,
  ) async {
    await openCreate(tester);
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
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Tìm thấy 3 đồ vật · 3 cụm'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
