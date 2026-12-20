import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/lesson.dart';
import '../services/image_service.dart';
import '../services/lesson_generator.dart';
import 'study_controller.dart';

enum CreateStage { idle, previewing, generating, result, failed }

class CreateState {
  const CreateState({
    this.stage = CreateStage.idle,
    this.imagePath,
    this.requestId,
    this.lesson,
    this.message,
    this.permissionDenied,
    this.working = false,
    this.savedLessonId,
    this.quota,
    this.retryable = true,
  });

  final CreateStage stage;
  final String? imagePath;
  final String? requestId;
  final Lesson? lesson;

  /// A user-facing explanation of the last problem, if any.
  final String? message;

  /// Set when the camera/photo permission was refused, so the UI can offer
  /// the other source and the system settings.
  final PhotoSource? permissionDenied;

  /// True while rebuilding the paragraph or saving; blocks repeated taps.
  final bool working;
  final String? savedLessonId;

  /// Daily allowance, when the generator reports one.
  final GeneratorQuota? quota;

  /// False after a failure that the same photo cannot recover from (no
  /// allowance left, no object found): the UI then asks for another photo.
  final bool retryable;

  bool get saved => savedLessonId != null;
  bool get generating => stage == CreateStage.generating;

  CreateState copyWith({
    CreateStage? stage,
    String? imagePath,
    String? requestId,
    Lesson? lesson,
    String? message,
    PhotoSource? permissionDenied,
    bool? working,
    String? savedLessonId,
    GeneratorQuota? quota,
    bool? retryable,
    bool clearMessage = false,
    bool clearDenied = false,
  }) => CreateState(
    stage: stage ?? this.stage,
    imagePath: imagePath ?? this.imagePath,
    requestId: requestId ?? this.requestId,
    lesson: lesson ?? this.lesson,
    message: clearMessage ? null : (message ?? this.message),
    permissionDenied: clearDenied
        ? null
        : (permissionDenied ?? this.permissionDenied),
    working: working ?? this.working,
    savedLessonId: savedLessonId ?? this.savedLessonId,
    quota: quota ?? this.quota,
    retryable: retryable ?? this.retryable,
  );
}

final createLessonProvider =
    NotifierProvider<CreateLessonController, CreateState>(
      CreateLessonController.new,
    );

class CreateLessonController extends Notifier<CreateState> {
  static const generationTimeout = Duration(seconds: 30);
  static final _random = Random();

  // Generation is only ever started from [confirm], after the learner has
  // seen the photo and agreed; picking or cancelling never costs a request.
  bool _inFlight = false;

  @override
  CreateState build() => const CreateState();

  void reset() {
    if (_inFlight) return;
    state = const CreateState();
  }

  String _newRequestId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_random.nextInt(1 << 32).toRadixString(36)}';

  Future<void> pick(PhotoSource source) async {
    if (_inFlight || state.working) return;
    final result = await ref.read(imageSourceProvider).pick(source);
    if (!ref.mounted || _inFlight) return;
    switch (result) {
      case PickedPhoto(:final path):
        state = CreateState(
          stage: CreateStage.previewing,
          imagePath: path,
          requestId: _newRequestId(),
          quota: state.quota,
        );
        unawaited(refreshQuota());
      case PickCancelled():
        // Cancelling the picker leaves things exactly as they were.
        break;
      case PickDenied(:final source):
        state = state.copyWith(
          permissionDenied: source,
          message: source == PhotoSource.camera
              ? 'Chưa có quyền dùng camera. Bạn có thể mở Cài đặt để cấp quyền, '
                    'hoặc chọn ảnh có sẵn trong thư viện.'
              : 'Chưa có quyền đọc ảnh. Bạn có thể mở Cài đặt để cấp quyền, '
                    'hoặc chụp ảnh bằng camera.',
        );
      case PickFailed():
        state = state.copyWith(
          clearDenied: true,
          message:
              'Không đọc được ảnh này. Hãy chọn một ảnh khác (JPEG hoặc HEIC).',
        );
    }
  }

  /// The one-tap path: take or pick a photo and start analysing it at once.
  /// A cancelled or refused picker leaves everything as it was and costs
  /// nothing; only a photo that was really chosen is sent.
  Future<void> capture(PhotoSource source) async {
    await pick(source);
    if (ref.mounted && state.stage == CreateStage.previewing) await confirm();
  }

  /// Starts the one analysis request for the previewed photo.
  Future<void> confirm() async {
    final path = state.imagePath;
    final requestId = state.requestId;
    final stage = state.stage;
    if (_inFlight ||
        path == null ||
        requestId == null ||
        (stage != CreateStage.previewing && stage != CreateStage.failed)) {
      return;
    }
    _inFlight = true;
    state = state.copyWith(
      stage: CreateStage.generating,
      clearMessage: true,
      clearDenied: true,
    );
    try {
      final lesson = await ref
          .read(lessonGeneratorProvider)
          .generate(requestId: requestId, imagePath: path)
          .timeout(generationTimeout);
      validateLesson(lesson);
      if (!ref.mounted) return;
      state = state.copyWith(stage: CreateStage.result, lesson: lesson);
      unawaited(refreshQuota());
    } on LessonGenerationException catch (error) {
      _fail(error.message, retryable: error.retryable, quota: error.quota);
    } on TimeoutException {
      _fail('Việc tạo bài mất quá lâu. Ảnh vẫn được giữ, bạn có thể thử lại.');
    } on InvalidLessonException {
      _fail(
        'Nội dung tạo ra chưa hợp lệ nên chưa được hiển thị. '
        'Hãy thử lại hoặc chọn ảnh khác.',
      );
    } catch (_) {
      _fail(
        'Chưa tạo được bài học. Hãy kiểm tra kết nối rồi thử lại; '
        'ảnh vẫn được giữ.',
      );
    } finally {
      _inFlight = false;
    }
  }

  void _fail(String message, {bool retryable = true, GeneratorQuota? quota}) {
    if (!ref.mounted) return;
    state = state.copyWith(
      stage: CreateStage.failed,
      message: message,
      retryable: retryable,
      quota: quota,
    );
  }

  /// Best effort: the allowance line is a convenience, never a blocker.
  Future<void> refreshQuota() async {
    try {
      final quota = await ref.read(lessonGeneratorProvider).quota();
      if (ref.mounted && quota != null) state = state.copyWith(quota: quota);
    } catch (_) {
      // Keep showing the last known value.
    }
  }

  /// Back to the previewed photo, e.g. to pick another one.
  void backToPreview() {
    if (_inFlight) return;
    state = CreateState(
      stage: state.imagePath == null
          ? CreateStage.idle
          : CreateStage.previewing,
      imagePath: state.imagePath,
      requestId: state.requestId,
      quota: state.quota,
    );
  }

  void removeObject(String objectId) {
    final lesson = state.lesson;
    if (lesson == null || state.saved || state.working) return;
    state = state.copyWith(lesson: lesson.removeObject(objectId));
  }

  void setPhraseSelected(String phraseId, bool selected) {
    final lesson = state.lesson;
    if (lesson == null || state.saved || state.working) return;
    state = state.copyWith(lesson: lesson.setSelected(phraseId, selected));
  }

  /// Rebuilds only the paragraph after objects were removed (US-09).
  Future<void> regenerateParagraph() async {
    final lesson = state.lesson;
    if (lesson == null || state.working || _inFlight || state.saved) return;
    state = state.copyWith(working: true, clearMessage: true);
    try {
      final updated = await ref
          .read(lessonGeneratorProvider)
          .regenerateParagraph(lesson)
          .timeout(generationTimeout);
      if (!ref.mounted) return;
      state = state.copyWith(lesson: updated, working: false);
    } on LessonGenerationException catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(working: false, message: error.message);
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        working: false,
        message: 'Chưa tạo lại được đoạn văn. Hãy thử lại.',
      );
    }
  }

  /// Copies the photo into app storage, then stores the lesson. "Saved" is
  /// only reported after both succeeded.
  Future<void> save() async {
    final lesson = state.lesson;
    if (lesson == null || state.working || state.saved || _inFlight) return;
    if (lesson.stale || lesson.retainedObjects.isEmpty) {
      state = state.copyWith(
        message: 'Hãy tạo lại đoạn văn cho các đồ vật còn lại trước khi lưu.',
      );
      return;
    }
    state = state.copyWith(working: true, clearMessage: true);
    try {
      final storedPath = await ref
          .read(imageStoreProvider)
          .persist(lesson.imagePath, lesson.requestId);
      final stored = Lesson(
        id: lesson.id,
        requestId: lesson.requestId,
        imagePath: storedPath,
        createdAt: lesson.createdAt,
        objects: lesson.objects,
        paragraph: lesson.paragraph,
      );
      final ok = await ref.read(studyProvider.notifier).saveLesson(stored);
      if (!ref.mounted) return;
      if (ok) {
        state = state.copyWith(
          working: false,
          lesson: stored,
          savedLessonId: stored.id,
        );
      } else {
        state = state.copyWith(
          working: false,
          message: 'Chưa lưu được bài học. Hãy thử lại.',
        );
      }
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        working: false,
        message:
            'Chưa lưu được bài học. Hãy kiểm tra dung lượng trống rồi thử lại.',
      );
    }
  }
}
