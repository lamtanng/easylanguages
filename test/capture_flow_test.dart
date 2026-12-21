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
  setUp(() {
    h = Harness();
    // A photo still loading in an earlier test must not be reused by this one.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });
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
    await tester.tap(find.byKey(const Key('capture-button')));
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
    expect(find.text('Chạm một từ để học'), findsNothing);
    expect(find.text('Đoạn văn'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the answer is the photo with a name on every object', (
    tester,
  ) async {
    await openCreate(tester);
    await tester.tap(find.byKey(const Key('shutter')));
    await tester.pumpAndSettle();
    // Let the missing test photo fail to load, as it does on a device.
    for (var i = 0; i < 20 && find.text('laptop').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }
    expect(find.text('Chạm một từ để học'), findsNothing);
    expect(find.text('Đoạn văn'), findsOneWidget);
    expect(find.text('Bắt đầu học'), findsNothing);
    await tester.tap(find.text('laptop'));
    await tester.pumpAndSettle();
    expect(find.text('Nghe mẫu'), findsOneWidget);
    expect(find.text('Nói'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
