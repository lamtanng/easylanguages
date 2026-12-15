import 'package:easy_languages/app.dart';
import 'package:easy_languages/services/image_service.dart';
import 'package:easy_languages/services/lesson_generator.dart';
import 'package:easy_languages/state/lesson_controller.dart';
import 'package:easy_languages/state/study_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'create_lesson_test.dart' show Harness;

const twoLeft = GeneratorQuota(limit: 3, used: 1, remaining: 2);
const noneLeft = GeneratorQuota(limit: 3, used: 3, remaining: 0);

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  test(
    'the allowance is read after picking and after a lesson is made',
    () async {
      h.generator.quotaValue = twoLeft;
      await h.create.pick(PhotoSource.camera);
      await Future<void>.delayed(Duration.zero);
      expect(h.state.quota?.remaining, 2);

      h.generator.quotaValue = const GeneratorQuota(
        limit: 3,
        used: 2,
        remaining: 1,
      );
      await h.create.confirm();
      await Future<void>.delayed(Duration.zero);
      expect(h.state.stage, CreateStage.result);
      expect(h.state.quota?.remaining, 1);
    },
  );

  test('a missing allowance (sample generator) simply shows nothing', () async {
    await h.create.pick(PhotoSource.camera);
    await Future<void>.delayed(Duration.zero);
    expect(h.state.quota, isNull);
  });

  test('an exhausted allowance fails without offering a retry', () async {
    await h.create.pick(PhotoSource.camera);
    h.generator.failWith = const LessonGenerationException(
      'quota_exceeded',
      'Bạn đã dùng hết lượt tạo bài hôm nay. Lượt mới có từ 00:00.',
      retryable: false,
      quota: noneLeft,
    );
    await h.create.confirm();
    expect(h.state.stage, CreateStage.failed);
    expect(h.state.message, contains('hết lượt'));
    expect(h.state.retryable, isFalse);
    expect(h.state.quota?.remaining, 0);
    // The photo is kept, but picking another one clears the dead end.
    h.generator.failWith = null;
    await h.create.pick(PhotoSource.gallery);
    expect(h.state.stage, CreateStage.previewing);
    expect(h.state.retryable, isTrue);
    expect(h.state.message, isNull);
  });

  test(
    'a temporary failure stays retryable with the same request id',
    () async {
      await h.create.pick(PhotoSource.camera);
      final requestId = h.state.requestId;
      h.generator.failWith = const LessonGenerationException(
        'provider_error',
        'Dịch vụ AI đang bận.',
      );
      await h.create.confirm();
      expect(h.state.retryable, isTrue);
      h.generator.failWith = null;
      await h.create.confirm();
      expect(h.state.stage, CreateStage.result);
      expect(h.state.requestId, requestId);
    },
  );

  test('a paragraph failure shows the server-side explanation', () async {
    await h.container.read(studyProvider.future);
    await h.create.pick(PhotoSource.camera);
    await h.create.confirm();
    h.create.removeObject('laptop');
    h.generator.failWith = const LessonGenerationException(
      'rate_limited',
      'Bạn thao tác hơi nhanh.',
    );
    await h.create.regenerateParagraph();
    expect(h.state.message, 'Bạn thao tác hơi nhanh.');
    expect(h.state.working, isFalse);
    expect(h.state.lesson!.stale, isTrue);
  });

  testWidgets('the preview shows the allowance and hides a pointless retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    h.generator.quotaValue = twoLeft;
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
    await tester.tap(find.text('Chụp ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Còn 2/3 lượt tạo bài hôm nay.'), findsOneWidget);
    expect(find.text('Tạo bài học'), findsOneWidget);

    h.generator.failWith = const LessonGenerationException(
      'no_objects',
      'Không thấy đồ vật rõ ràng trong ảnh.',
      retryable: false,
    );
    await tester.tap(find.text('Tạo bài học'));
    await tester.pumpAndSettle();
    expect(find.text('Không thấy đồ vật rõ ràng trong ảnh.'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text('Tạo bài học'), findsNothing);
    expect(find.text('Chọn ảnh có sẵn'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
