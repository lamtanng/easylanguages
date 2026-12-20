import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/lesson.dart';
import '../services/image_service.dart';
import '../state/lesson_controller.dart';
import 'lesson_screens.dart' show MockNotice, togglePhrasePlayback;
import 'lesson_viewer.dart';
import 'point_labels.dart';
import 'screens.dart' show playingPhraseProvider;

// The capture-first journey: shoot -> analysing -> overview of every object ->
// one phrase at a time -> the paragraph and saving.

const _dark = Color(0xFF0E1511);
const _ink = Color(0xFF1F3A2F);
const _muted = Color(0xFF4F5B54);
const _green = Color(0xFF244A3C);
const _paper = Color(0xFFF7F5F0);
const _chip = Color(0xFFE3EEE7);

/// The phrase the learner practises for an object: its focus phrase.
LessonPhrase learnPhraseOf(LessonObject object) => object.phrases.firstWhere(
  (p) => p.focus,
  orElse: () => object.phrases.first,
);

/// A round control that sits on a photo and stays readable on any picture.
class PhotoRoundButton extends StatelessWidget {
  const PhotoRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      backgroundColor: _dark.withValues(alpha: 0.66),
      foregroundColor: Colors.white,
      fixedSize: const Size(44, 44),
    ),
  );
}

// ---------------------------------------------------------------- the photo

/// The photo, as large as fits its box, with the dots and tags of [objects].
class PhotoStage extends StatefulWidget {
  const PhotoStage({
    required this.path,
    required this.objects,
    required this.selectedId,
    this.mode = TagMode.all,
    this.onSelect,
    super.key,
  });

  final String path;
  final List<LessonObject> objects;
  final String? selectedId;
  final TagMode mode;
  final ValueChanged<String>? onSelect;

  @override
  State<PhotoStage> createState() => _PhotoStageState();
}

class _PhotoStageState extends State<PhotoStage> {
  Size? _size;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    final size = Size(
      info.image.width.toDouble(),
      info.image.height.toDouble(),
    );
    if (mounted && size != _size) setState(() => _size = size);
  }, onError: (_, _) {});

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _size = null;
    _stream = FileImage(File(widget.path)).resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  @override
  void didUpdateWidget(PhotoStage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final image = _size;
      if (image == null || !box.hasBoundedHeight) {
        return const SizedBox.expand();
      }
      final scale = math.min(
        box.maxWidth / image.width,
        box.maxHeight / image.height,
      );
      final w = image.width * scale;
      final h = image.height * scale;
      return Stack(
        children: [
          Positioned(
            left: (box.maxWidth - w) / 2,
            top: (box.maxHeight - h) / 2,
            width: w,
            height: h,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(widget.path),
                  fit: BoxFit.fill,
                  errorBuilder: (_, _, _) => const ColoredBox(
                    color: Color(0xFF27352C),
                    child: Icon(Icons.image_not_supported_outlined, size: 40),
                  ),
                ),
                PointLabels(
                  objects: widget.objects,
                  selectedId: widget.selectedId,
                  mode: widget.mode,
                  onSelect: widget.onSelect ?? (_) {},
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

// ------------------------------------------------------------------ shoot

/// The first screen of the create journey: one big shutter, nothing else to
/// decide. A photo that was taken or picked is analysed at once.
class CaptureHome extends ConsumerStatefulWidget {
  const CaptureHome({required this.state, super.key});
  final CreateState state;

  @override
  ConsumerState<CaptureHome> createState() => _CaptureHomeState();
}

class _CaptureHomeState extends ConsumerState<CaptureHome> {
  @override
  void initState() {
    super.initState();
    // Show the allowance before the shot, not after.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(createLessonProvider.notifier).refreshQuota());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final controller = ref.read(createLessonProvider.notifier);
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: _dark,
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, pad.top + 4, 24, pad.bottom + 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Transform.translate(
                  offset: const Offset(-12, 0),
                  child: PhotoRoundButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Quay lại',
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                  ),
                ),
              ),
              const Spacer(),
              const Text(
                'Chụp một góc quen thuộc',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Bàn làm việc, bếp hay phòng khách đều được. App tìm vài đồ vật '
                'trong ảnh và gợi ý cụm tiếng Anh bạn dùng được ngay.',
                style: TextStyle(
                  color: Color(0xCCFFFFFF),
                  fontSize: 16,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              const MockNotice(),
              if (state.message != null && state.stage != CreateStage.failed)
                CaptureMessage(message: state.message!),
              if (state.permissionDenied != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse('app-settings:')),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Mở Cài đặt'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Chọn ảnh có sẵn',
                    onPressed: () => controller.capture(PhotoSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white24,
                      foregroundColor: Colors.white,
                      fixedSize: const Size(56, 56),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Chụp ảnh',
                    child: GestureDetector(
                      key: const Key('shutter'),
                      onTap: () => controller.capture(PhotoSource.camera),
                      child: Container(
                        width: 84,
                        height: 84,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 56),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                state.quota == null
                    ? 'Ảnh bạn chụp được gửi tới dịch vụ AI để nhận diện đồ vật, '
                          'không nhận diện danh tính người trong ảnh.'
                    : 'Ảnh bạn chụp được gửi tới dịch vụ AI để nhận diện đồ vật. '
                          'Còn ${state.quota!.remaining}/${state.quota!.limit} '
                          'lượt tạo bài hôm nay.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0x99FFFFFF),
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CaptureMessage extends StatelessWidget {
  const CaptureMessage({required this.message, super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFFCE7E2),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Semantics(
      liveRegion: true,
      child: Text(message, style: const TextStyle(height: 1.5, color: _ink)),
    ),
  );
}

// -------------------------------------------------------------- analysing

/// The wait after the shutter: the photo, dimmed, with a scanning line and the
/// three things the app is doing. The steps follow the clock, not the server,
/// which reports no progress; the screen ends when the answer arrives.
class AnalyzingScreen extends StatefulWidget {
  const AnalyzingScreen({required this.imagePath, super.key});
  final String? imagePath;

  @override
  State<AnalyzingScreen> createState() => _AnalyzingScreenState();
}

class _AnalyzingScreenState extends State<AnalyzingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  Timer? _clock;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // People who asked for less motion get a still photo.
    if (MediaQuery.disableAnimationsOf(context)) {
      _scan.stop();
    } else if (!_scan.isAnimating) {
      _scan.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final path = widget.imagePath;
    // 0 reading, 1 finding objects, 2 choosing phrases.
    final stage = _seconds < 4 ? 1 : 2;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: _dark),
          if (path != null)
            Opacity(
              opacity: 0.5,
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          AnimatedBuilder(
            animation: _scan,
            builder: (context, _) => Align(
              alignment: Alignment(0, -1 + 1.2 * _scan.value),
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  color: const Color(0xFF6FD6A0),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6FD6A0).withValues(alpha: 0.6),
                      blurRadius: 22,
                      spreadRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _dark.withValues(alpha: 0),
                  _dark.withValues(alpha: 0),
                  _dark,
                ],
                stops: const [0, 0.4, 0.78],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(28, 0, 28, pad.bottom + 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: const Text(
                    'Đang phân tích ảnh của bạn…',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Thường mất khoảng 10 giây. Hãy giữ màn hình này mở.',
                  style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 15),
                ),
                const SizedBox(height: 24),
                _Step(label: 'Đã đọc ảnh', state: _StepState.done),
                const SizedBox(height: 14),
                _Step(
                  label: 'Đang tìm đồ vật',
                  state: stage == 1 ? _StepState.running : _StepState.done,
                ),
                const SizedBox(height: 14),
                _Step(
                  label: 'Đang chọn cụm từ hay dùng',
                  state: stage == 2 ? _StepState.running : _StepState.waiting,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, running, waiting }

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.state});
  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 22,
        height: 22,
        child: switch (state) {
          _StepState.done => const Icon(
            Icons.check_rounded,
            color: Color(0xFF6FD6A0),
            size: 22,
          ),
          _StepState.running => const CircularProgressIndicator(
            strokeWidth: 3,
            color: Colors.white,
          ),
          _StepState.waiting => DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white38, width: 3),
            ),
          ),
        },
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            color: state == _StepState.waiting ? Colors.white54 : Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

// ------------------------------------------------------- after the answer

enum _ResultStep { overview, learn, finish }

/// Overview -> learn each phrase -> paragraph and saving, for a fresh lesson.
class ResultFlow extends ConsumerStatefulWidget {
  const ResultFlow({required this.state, super.key});
  final CreateState state;

  @override
  ConsumerState<ResultFlow> createState() => _ResultFlowState();
}

class _ResultFlowState extends ConsumerState<ResultFlow> {
  _ResultStep _step = _ResultStep.overview;
  int _start = 0;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final lesson = state.lesson!;
    void leave() => context.canPop() ? context.pop() : context.go('/');
    switch (_step) {
      case _ResultStep.overview:
        return OverviewScreen(
          lesson: lesson,
          onBack: leave,
          onStart: (index) => setState(() {
            _start = index;
            _step = _ResultStep.learn;
          }),
          onRetake: ref.read(createLessonProvider.notifier).reset,
        );
      case _ResultStep.learn:
        return LearnScreen(
          key: ValueKey('learn-$_start'),
          lesson: lesson,
          startIndex: _start,
          onClose: () => setState(() => _step = _ResultStep.overview),
          onFinish: () => setState(() => _step = _ResultStep.finish),
        );
      case _ResultStep.finish:
        return LessonViewer(
          lesson: lesson,
          editable: true,
          create: state,
          startOnParagraph: true,
          onBack: () => setState(() => _step = _ResultStep.overview),
        );
    }
  }
}

// --------------------------------------------------------------- overview

/// Every object the app found, with the phrase to learn for each, so the
/// learner sees what is coming before the first one.
class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({
    required this.lesson,
    required this.onBack,
    required this.onStart,
    required this.onRetake,
    super.key,
  });

  final Lesson lesson;
  final VoidCallback onBack;
  final VoidCallback onRetake;

  /// Starts learning at this object (0 = from the beginning).
  final ValueChanged<int> onStart;

  @override
  ConsumerState<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends ConsumerState<OverviewScreen> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final objects = widget.lesson.retainedObjects;
    final pad = MediaQuery.paddingOf(context);
    final height = MediaQuery.sizeOf(context).height;
    final selected = objects.any((o) => o.id == _selectedId)
        ? _selectedId
        : objects.firstOrNull?.id;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: _dark,
        child: Column(
          children: [
            // The buttons sit over the corners of the photo area, so the photo
            // keeps every pixel it can get.
            Expanded(
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: pad.top + 8),
                    child: PhotoStage(
                      path: widget.lesson.imagePath,
                      objects: objects,
                      selectedId: selected,
                      onSelect: (id) => setState(() => _selectedId = id),
                    ),
                  ),
                  Positioned(
                    top: pad.top + 4,
                    left: 12,
                    child: PhotoRoundButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Quay lại',
                      onTap: widget.onBack,
                    ),
                  ),
                  Positioned(
                    top: pad.top + 4,
                    right: 12,
                    child: PhotoRoundButton(
                      icon: Icons.photo_camera_outlined,
                      tooltip: 'Chụp ảnh khác',
                      onTap: widget.onRetake,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              constraints: BoxConstraints(maxHeight: height * 0.64),
              decoration: const BoxDecoration(
                color: _paper,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(20, 18, 12, pad.bottom + 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tìm thấy ${objects.length} đồ vật · '
                    '${objects.length} cụm',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Chạm một cụm để học riêng, hoặc học lần lượt.',
                    style: TextStyle(color: _muted, fontSize: 14),
                  ),
                  if (widget.lesson.stale)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Đoạn văn sẽ được tạo lại cho các đồ vật còn lại '
                        'trước khi lưu.',
                        style: TextStyle(color: _muted, fontSize: 13),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      // A list adds the status bar height on top by default.
                      padding: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < objects.length; i++)
                          _OverviewRow(
                            object: objects[i],
                            selected: objects[i].id == selected,
                            onTap: () => widget.onStart(i),
                            onRemove: objects.length > 1
                                ? () => ref
                                      .read(createLessonProvider.notifier)
                                      .removeObject(objects[i].id)
                                : null,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilledButton(
                      onPressed: objects.isEmpty
                          ? null
                          : () => widget.onStart(0),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        textStyle: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: const Text('Bắt đầu học'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewRow extends ConsumerWidget {
  const _OverviewRow({
    required this.object,
    required this.selected,
    required this.onTap,
    required this.onRemove,
  });

  final LessonObject object;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phrase = learnPhraseOf(object);
    final playing = ref.watch(playingPhraseProvider) == phrase.id;
    return Semantics(
      button: true,
      label: '${phrase.english}, ${phrase.meaning}. Học cụm này',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: _green.withValues(alpha: 0.12)),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 34,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFFB65B32)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      phrase.english,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 18,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${object.word} · ${phrase.meaning}',
                      style: const TextStyle(color: _muted, fontSize: 14),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: playing ? 'Dừng' : 'Nghe cụm: ${phrase.english}',
                onPressed: () => togglePhrasePlayback(
                  context,
                  ref,
                  phrase.id,
                  phrase.english,
                ),
                icon: Icon(
                  playing ? Icons.stop_rounded : Icons.volume_up_outlined,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: _chip,
                  foregroundColor: _green,
                  fixedSize: const Size(44, 44),
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Bỏ đồ vật: ${object.word}',
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded),
                  color: _muted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ learn

/// One phrase at a time: its object lit on the photo, the phrase large, and a
/// button to hear it. The learner says it aloud; nothing is recorded or scored.
class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({
    required this.lesson,
    required this.startIndex,
    required this.onClose,
    required this.onFinish,
    super.key,
  });

  final Lesson lesson;
  final int startIndex;
  final VoidCallback onClose;
  final VoidCallback onFinish;

  @override
  ConsumerState<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends ConsumerState<LearnScreen> {
  late int _index = widget.startIndex;
  bool _showIpa = false;

  List<LessonObject> get _objects => widget.lesson.retainedObjects;

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0) return;
    if (next >= _objects.length) {
      widget.onFinish();
      return;
    }
    unawaited(ref.read(playingPhraseProvider.notifier).stop());
    setState(() {
      _index = next;
      _showIpa = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final object = _objects[_index.clamp(0, _objects.length - 1)];
    final phrase = learnPhraseOf(object);
    final last = _index >= _objects.length - 1;
    final pad = MediaQuery.paddingOf(context);
    final playing = ref.watch(playingPhraseProvider) == phrase.id;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: _dark,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(12, pad.top + 4, 16, 4),
              child: Row(
                children: [
                  PhotoRoundButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    onTap: widget.onClose,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      label: 'Cụm ${_index + 1} trên ${_objects.length}',
                      child: Row(
                        children: [
                          for (var i = 0; i < _objects.length; i++)
                            Expanded(
                              child: Container(
                                height: 6,
                                margin: EdgeInsets.only(
                                  right: i == _objects.length - 1 ? 0 : 6,
                                ),
                                decoration: BoxDecoration(
                                  color: i <= _index
                                      ? Colors.white
                                      : Colors.white38,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PhotoStage(
                path: widget.lesson.imagePath,
                objects: [object],
                selectedId: object.id,
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: _paper,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(20, 22, 20, pad.bottom + 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${object.word} · ${object.wordMeaning}',
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    phrase.english,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 34,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    phrase.meaning,
                    style: const TextStyle(color: _ink, fontSize: 17),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => setState(() => _showIpa = !_showIpa),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 44),
                        foregroundColor: _muted,
                      ),
                      child: Text(_showIpa ? phrase.ipa : 'IPA ▾'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.tonalIcon(
                    onPressed: () => togglePhrasePlayback(
                      context,
                      ref,
                      phrase.id,
                      phrase.english,
                    ),
                    icon: Icon(
                      playing ? Icons.stop_rounded : Icons.volume_up_outlined,
                    ),
                    label: Text(playing ? 'Dừng' : 'Nghe cụm'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Nghe, rồi nói to cụm này theo giọng mẫu.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (_index > 0) ...[
                        IconButton(
                          tooltip: 'Cụm trước',
                          onPressed: () => _go(-1),
                          icon: const Icon(Icons.arrow_back_rounded),
                          style: IconButton.styleFrom(
                            side: const BorderSide(color: _green),
                            fixedSize: const Size(56, 56),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _go(1),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                            textStyle: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          child: Text(last ? 'Xem đoạn văn' : 'Cụm tiếp theo'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
