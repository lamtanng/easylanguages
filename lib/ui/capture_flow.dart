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
import 'lesson_screens.dart' show MockNotice;
import 'lesson_viewer.dart';
import 'point_labels.dart';

// The capture-first journey: shoot -> analysing -> the photo with a name on
// every object (see lesson_viewer.dart).

const _dark = Color(0xFF0E1511);
const _ink = Color(0xFF1F3A2F);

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

/// A fresh lesson goes straight to the photo with a name on every object. The
/// learner taps the ones they want; there is no fixed order and no lesson
/// start button.
class ResultFlow extends ConsumerWidget {
  const ResultFlow({required this.state, super.key});
  final CreateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LessonViewer(
    lesson: state.lesson!,
    editable: true,
    create: state,
    onBack: () => context.canPop() ? context.pop() : context.go('/'),
  );
}
