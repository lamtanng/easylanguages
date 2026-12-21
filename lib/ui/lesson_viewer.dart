import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/lesson.dart';
import '../services/voice_recorder.dart';
import '../state/lesson_controller.dart';
import '../state/study_controller.dart';
import 'lesson_screens.dart' show MockNotice, togglePhrasePlayback;
import 'point_labels.dart';
import 'screens.dart' show MessageCard, PlayingPhrase, playingPhraseProvider;

const _ink = Color(0xFF1F3A2F);
const _muted = Color(0xFF4F5B54);
const _green = Color(0xFF244A3C);
const _line = Color(0xFFD5DDD7);
const _recording = Color(0xFFB3261E);
const _stageBackground = Color(0xFF0E1511);

/// Where the learner is with the microphone for the open phrase.
enum _Mic { idle, recording, done }

/// A lesson as a photo: the picture fills the screen with a name on every
/// object, and nothing else until the learner taps one. Then a sheet rises
/// with the phrase and three round buttons (hear the model, say it, go on).
/// The paragraph is a separate full screen behind the "Đoạn văn" button. If
/// the sheet would cover the chosen dot, the photo moves up until it does not.
/// Used for a fresh lesson (editable, with a save button) and for a saved one.
class LessonViewer extends ConsumerStatefulWidget {
  const LessonViewer({
    required this.lesson,
    required this.editable,
    required this.onBack,
    this.backTooltip = 'Quay lại',
    this.startOnParagraph = false,
    this.actions = const [],
    this.create,
    super.key,
  });

  final Lesson lesson;
  final bool editable;
  final CreateState? create;

  /// The screen has no app bar: the viewer draws its own controls over the photo.
  final VoidCallback onBack;
  final String backTooltip;

  /// Opens on the paragraph screen.
  final bool startOnParagraph;

  /// Extra buttons for the top row (e.g. delete on a saved lesson).
  final List<Widget> actions;

  @override
  ConsumerState<LessonViewer> createState() => _LessonViewerState();
}

class _LessonViewerState extends ConsumerState<LessonViewer> {
  /// The tapped object; null while the learner is just looking at the photo.
  String? _selectedId;

  /// The phrase shown for the tapped object (it has a main one and others).
  String? _phraseId;
  late bool _paragraph = widget.startOnParagraph;
  _Mic _mic = _Mic.idle;
  String? _myVoice;
  Size? _imageSize;

  /// Pinch, drag and zoom of the photo; back to normal when a word opens.
  final TransformationController _zoom = TransformationController();
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) {
      final size = Size(
        info.image.width.toDouble(),
        info.image.height.toDouble(),
      );
      if (mounted && size != _imageSize) setState(() => _imageSize = size);
    },
    onError: (_, _) {
      // No photo to read: the names and the phrases still work on a placeholder.
      if (mounted && _imageSize == null) {
        setState(() => _imageSize = const Size(3, 4));
      }
    },
  );
  // Kept in fields: a State may not use ref while it is being disposed.
  late final VoiceRecorder _recorder;
  late final PlayingPhrase _playing;

  List<LessonObject> get _objects => widget.lesson.retainedObjects;
  LessonObject? get _selected =>
      _objects.where((o) => o.id == _selectedId).firstOrNull;
  int get _index => _objects.indexWhere((o) => o.id == _selectedId);
  bool get _canEdit =>
      widget.editable &&
      !(widget.create?.saved ?? false) &&
      !(widget.create?.working ?? false);

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(voiceRecorderProvider);
    _playing = ref.read(playingPhraseProvider.notifier);
    _resolveImage();
    // The main phrases are on the phone before anyone taps one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _prefetch([
        for (final o in _objects) _phraseOf(o).english,
        for (final o in _objects) o.word,
      ]);
      if (_paragraph) _prefetch([widget.lesson.paragraph.english]);
    });
  }

  void _resolveImage() {
    _stream?.removeListener(_listener);
    _imageSize = null;
    _stream = FileImage(
      File(widget.lesson.imagePath),
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void didUpdateWidget(LessonViewer old) {
    super.didUpdateWidget(old);
    if (old.lesson.imagePath != widget.lesson.imagePath) _resolveImage();
    // The open object was removed: close its sheet.
    if (_selectedId != null && _selected == null) {
      _resetSelection(speech: false);
    }
  }

  @override
  void dispose() {
    _zoom.dispose();
    _stream?.removeListener(_listener);
    _silence(speech: false);
    super.dispose();
  }

  // ------------------------------------------------------------- geometry

  double _sheetHeight(double viewHeight) =>
      math.min(math.max(420.0, viewHeight * 0.52), viewHeight * 0.7);

  /// The photo, as large as fits the screen, above the sheet. When the sheet
  /// would cover the chosen dot the photo moves up until it does not.
  Rect? _stageRect(Size view, double sheetHeight, double topSafe) {
    final image = _imageSize;
    if (image == null) return null;
    final scale = math.min(
      view.width / image.width,
      (view.height - topSafe) / image.height,
    );
    final w = image.width * scale;
    final h = image.height * scale;
    final sheetTop = view.height - sheetHeight;
    final area = sheetTop - topSafe;
    var top = h <= area ? topSafe + (area - h) / 2 : topSafe;
    final selected = _selected;
    if (selected != null) {
      final y = top + selected.anchor.y * h;
      final limit = sheetTop - 96;
      if (y > limit) top -= y - limit;
    }
    top = math.max(top, -(h - 140));
    return Rect.fromLTWH((view.width - w) / 2, top, w, h);
  }

  // ------------------------------------------------------------- actions

  void _prefetch(List<String> texts) {
    final slow = ref.read(studyProvider).asData?.value.data.slowSpeech ?? false;
    unawaited(
      ref
          .read(speechServiceProvider)
          .prefetch(texts, slow: slow)
          .then<void>((_) {}, onError: (_) {}),
    );
  }

  LessonPhrase _phraseOf(LessonObject object) {
    final chosen = object.phrases.where((p) => p.id == _phraseId).firstOrNull;
    return chosen ??
        object.phrases.where((p) => p.focus).firstOrNull ??
        object.phrases.first;
  }

  /// Stops the microphone and everything still playing. [speech] is false
  /// where a provider may not be changed (dispose, a rebuild).
  void _silence({bool speech = true}) {
    unawaited(_recorder.stop().then<void>((_) {}, onError: (_) {}));
    unawaited(_recorder.stopPlayback().then<void>((_) {}, onError: (_) {}));
    if (speech) unawaited(_playing.stop());
  }

  /// Forgets the open object, its recording, and anything still playing.
  void _resetSelection({bool speech = true}) {
    _silence(speech: speech);
    _selectedId = null;
    _phraseId = null;
    _mic = _Mic.idle;
    _myVoice = null;
  }

  void _select(String id) {
    if (!_objects.any((o) => o.id == id)) return;
    setState(() {
      final same = id == _selectedId;
      _resetSelection();
      if (!same) _selectedId = id;
      _zoom.value = Matrix4.identity();
    });
  }

  void _close() => setState(_resetSelection);

  /// "Skip" and "Next": the object below this one on the list; after the last
  /// one the sheet closes.
  void _next() {
    final next = _index + 1;
    if (next < _objects.length) {
      _select(_objects[next].id);
    } else {
      _close();
    }
  }

  void _pickPhrase(String id) => setState(() {
    _silence();
    _phraseId = id;
    _mic = _Mic.idle;
    _myVoice = null;
  });

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _micTap() async {
    try {
      if (_mic == _Mic.recording) {
        final path = await _recorder.stop();
        if (!mounted) return;
        setState(() {
          _myVoice = path;
          _mic = path == null ? _Mic.idle : _Mic.done;
        });
        if (path == null) _showMessage('Chưa ghi được giọng. Hãy thử lại.');
        return;
      }
      // Nothing should talk over the learner.
      await _playing.stop();
      final started = await _recorder.start();
      if (!mounted) return;
      if (!started) {
        _showMessage('Hãy cho phép dùng micro trong Cài đặt để nói thử.');
        return;
      }
      setState(() {
        _myVoice = null;
        _mic = _Mic.recording;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _mic = _Mic.idle);
        _showMessage('Chưa dùng được micro. Hãy thử lại.');
      }
    }
  }

  Future<void> _playMine() async {
    final path = _myVoice;
    if (path == null) return;
    await _playing.stop();
    try {
      await _recorder.play(path);
    } catch (_) {
      _showMessage('Chưa phát lại được giọng của bạn.');
    }
  }

  void _hear(LessonPhrase phrase) =>
      togglePhrasePlayback(context, ref, 'phrase-${phrase.id}', phrase.english);

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final view = Size(box.maxWidth, box.maxHeight);
        final pad = MediaQuery.paddingOf(context);
        final selected = _selected;
        final sheetHeight = selected == null ? 0.0 : _sheetHeight(view.height);
        final rect = _stageRect(view, sheetHeight, pad.top);
        final create = widget.create;
        final saved = create?.saved ?? false;
        final showSave = widget.editable && create != null && !saved;
        final canChangePhoto = showSave && !create.working;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: ColoredBox(
            color: _stageBackground,
            child: Stack(
              children: [
                // The photo again, dimmed and blurred, behind the sharp one: the
                // bands above and below it are not empty black.
                Positioned.fill(
                  child: _Backdrop(path: widget.lesson.imagePath),
                ),
                if (rect != null)
                  Positioned.fill(
                    child: InteractiveViewer(
                      key: const Key('photo-zoom'),
                      transformationController: _zoom,
                      minScale: 1,
                      maxScale: 5,
                      child: SizedBox(
                        width: view.width,
                        height: view.height,
                        child: Stack(
                          children: [
                            // A tap on the bare photo or the dark bands closes
                            // the open word.
                            Positioned.fill(
                              child: GestureDetector(
                                key: const Key('photo-background'),
                                behavior: HitTestBehavior.opaque,
                                onTap: selected == null ? null : _close,
                              ),
                            ),
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              left: rect.left,
                              top: rect.top,
                              width: rect.width,
                              height: rect.height,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: selected == null ? null : _close,
                                child: _Stage(
                                  path: widget.lesson.imagePath,
                                  objects: _objects,
                                  selectedId: _selectedId,
                                  onSelect: _select,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                // A soft dark fade behind the controls keeps them readable on a
                // bright photo.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: pad.top + 64,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xCC0E1511), Color(0x000E1511)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: pad.top + 4,
                  left: 4,
                  right: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ViewerRoundButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: widget.backTooltip,
                            onTap: widget.onBack,
                          ),
                          // The buttons on the right shrink to fit a narrow
                          // screen or large text instead of overflowing.
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (canChangePhoto) ...[
                                    ViewerRoundButton(
                                      icon: Icons.photo_camera_outlined,
                                      tooltip: 'Chọn ảnh khác',
                                      onTap: ref
                                          .read(createLessonProvider.notifier)
                                          .backToPreview,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  for (final action in widget.actions) ...[
                                    action,
                                    const SizedBox(width: 8),
                                  ],
                                  if (showSave) ...[
                                    const SizedBox(width: 8),
                                    _SavePill(
                                      create: create,
                                      lesson: widget.lesson,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.editable) const MockNotice(),
                            if (create?.message != null &&
                                !saved &&
                                widget.editable)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: MessageCard(
                                  message: create!.message!,
                                  isError: true,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected == null && _objects.isNotEmpty)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: pad.bottom + 20,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ParagraphButton(
                          onTap: () {
                            _prefetch([widget.lesson.paragraph.english]);
                            setState(() {
                              _resetSelection();
                              _paragraph = true;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                if (_objects.isEmpty)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: pad.bottom + 28,
                    child: const MessageCard(
                      message:
                          'Không còn đồ vật nào phù hợp. Hãy chọn một ảnh khác để tạo bài.',
                    ),
                  ),
                if (selected != null)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 1, end: 0),
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, child) => Transform.translate(
                          offset: Offset(0, t * sheetHeight),
                          child: child,
                        ),
                        child: SizedBox(
                          key: const Key('lesson-sheet'),
                          height: sheetHeight,
                          child: _PhraseSheet(
                            object: selected,
                            phrase: _phraseOf(selected),
                            mic: _mic,
                            editable: _canEdit,
                            bottomInset: pad.bottom,
                            waiting: ref.read(speechServiceProvider).waiting,
                            onClose: _close,
                            onPickPhrase: _pickPhrase,
                            onHear: () => _hear(_phraseOf(selected)),
                            onHearWord: () => togglePhrasePlayback(
                              context,
                              ref,
                              'word-${selected.id}',
                              selected.word,
                            ),
                            onMic: _micTap,
                            onPlayMine: _playMine,
                            onNext: _next,
                            onRemove: () => ref
                                .read(createLessonProvider.notifier)
                                .removeObject(selected.id),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_paragraph)
                  Positioned.fill(
                    child: _ParagraphView(
                      lesson: widget.lesson,
                      create: showSave ? create : null,
                      saved: saved && widget.editable,
                      bottomInset: pad.bottom,
                      onClose: () => setState(() => _paragraph = false),
                      onOpenObject: (id) => setState(() {
                        _paragraph = false;
                        _resetSelection();
                        _selectedId = id;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- the photo

class _Stage extends StatelessWidget {
  const _Stage({
    required this.path,
    required this.objects,
    required this.selectedId,
    required this.onSelect,
  });

  final String path;
  final List<LessonObject> objects;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Image.file(
        File(path),
        fit: BoxFit.fill,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: Color(0xFFE6EBDC),
          child: Icon(Icons.image_not_supported_outlined, size: 40),
        ),
      ),
      PointLabels(
        objects: objects,
        selectedId: selectedId,
        mode: TagMode.all,
        onSelect: onSelect,
      ),
    ],
  );
}

/// The photo again, dimmed and blurred, to fill the screen behind the sharp one.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: 24,
            sigmaY: 24,
            tileMode: TileMode.clamp,
          ),
          child: Image.file(
            File(path),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        const ColoredBox(color: Color(0xB30E1511)),
      ],
    ),
  );
}

/// The way to the paragraph: the one big button on the photo, at the bottom
/// where a thumb reaches.
class _ParagraphButton extends StatelessWidget {
  const _ParagraphButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 360),
    child: SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.article_outlined),
        label: const Text('Đoạn văn'),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          fixedSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- the sheet

/// What the learner works on: the phrase big, its sound and meaning, and the
/// three round buttons. The same shape for every phrase.
class _PhraseSheet extends StatelessWidget {
  const _PhraseSheet({
    required this.object,
    required this.phrase,
    required this.mic,
    required this.editable,
    required this.bottomInset,
    required this.waiting,
    required this.onClose,
    required this.onPickPhrase,
    required this.onHear,
    required this.onHearWord,
    required this.onMic,
    required this.onPlayMine,
    required this.onNext,
    required this.onRemove,
  });

  final LessonObject object;
  final LessonPhrase phrase;
  final _Mic mic;
  final bool editable;
  final double bottomInset;
  final ValueListenable<bool> waiting;
  final VoidCallback onClose;
  final ValueChanged<String> onPickPhrase;
  final VoidCallback onHear;
  final VoidCallback onHearWord;
  final VoidCallback onMic;
  final VoidCallback onPlayMine;
  final VoidCallback onNext;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final p in object.phrases)
        if (p.id != phrase.id) p,
    ];
    final recording = mic == _Mic.recording;
    final done = mic == _Mic.done;
    return Material(
      color: Colors.white,
      elevation: 14,
      shadowColor: Colors.black,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Semantics(
            button: true,
            label: 'Đóng',
            child: GestureDetector(
              key: const Key('sheet-handle'),
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 300) onClose();
              },
              child: SizedBox(
                height: 40,
                width: double.infinity,
                child: Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFC3CCC6),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        // The word on its own: tap to hear it. Quieter than the
                        // big buttons below, which are for the whole phrase.
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: InkWell(
                            key: const Key('word-button'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: onHearWord,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ValueListenableBuilder<bool>(
                                    valueListenable: waiting,
                                    builder: (context, busy, _) => busy
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: _muted,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.volume_up_outlined,
                                            size: 18,
                                            color: _muted,
                                          ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: object.word,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: _ink,
                                            ),
                                          ),
                                          TextSpan(
                                            text:
                                                '  ${object.wordIpa} · ${object.wordMeaning}',
                                          ),
                                        ],
                                      ),
                                      style: const TextStyle(
                                        color: _muted,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (editable)
                        IconButton(
                          tooltip: 'Bỏ đồ vật này',
                          onPressed: onRemove,
                          icon: const Icon(Icons.delete_outline),
                          color: _muted,
                        ),
                    ],
                  ),
                  Text(
                    phrase.english,
                    key: const Key('sheet-phrase'),
                    style: const TextStyle(
                      fontSize: 32,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    phrase.ipa,
                    style: const TextStyle(color: _muted, fontSize: 17),
                  ),
                  Text(
                    phrase.meaning,
                    style: const TextStyle(color: _ink, fontSize: 17),
                  ),
                  if (others.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final p in others)
                            ActionChip(
                              label: Text(p.english),
                              onPressed: () => onPickPhrase(p.id),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.padded,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Fixed above the buttons, so it is never scrolled out of sight.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (recording)
                  const Center(
                    child: Text(
                      'Đang ghi… chạm Dừng khi nói xong.',
                      style: TextStyle(
                        color: _recording,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (done)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onPlayMine,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Giọng của bạn'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onHear,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Bản mẫu'),
                        ),
                      ),
                    ],
                  )
                else
                  const Center(
                    child: Text(
                      'Nghe mẫu, nói thử, hoặc đi tiếp. Tùy bạn.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, fontSize: 15),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 12 + bottomInset),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: waiting,
                  builder: (context, busy, _) => _RoundAction(
                    key: const Key('hear-button'),
                    icon: Icons.volume_up_outlined,
                    label: 'Nghe mẫu',
                    busy: busy,
                    onTap: recording ? null : onHear,
                  ),
                ),
                _RoundAction(
                  key: const Key('mic-button'),
                  icon: recording ? Icons.stop_rounded : Icons.mic_rounded,
                  label: recording ? 'Dừng' : (done ? 'Nói lại' : 'Nói'),
                  size: 80,
                  fill: recording ? _recording : _green,
                  onTap: onMic,
                ),
                _RoundAction(
                  key: const Key('next-button'),
                  icon: Icons.skip_next_rounded,
                  label: done ? 'Tiếp' : 'Bỏ qua',
                  fill: done ? _green : null,
                  onTap: recording ? null : onNext,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A round button with its name under it: the name is what a new learner reads.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 60,
    this.fill,
    this.busy = false,
    super.key,
  });

  /// Shows a spinner instead of the icon: the app is waiting for something.
  final bool busy;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  /// A solid colour for the main button; the others are outlined.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: SizedBox(
          width: 96,
          // The name under the circle is part of the button.
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Column(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fill ?? Colors.white,
                    border: fill == null
                        ? Border.all(color: _line, width: 1.5)
                        : null,
                  ),
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: busy
                        ? Padding(
                            padding: EdgeInsets.all(size * 0.28),
                            child: const CircularProgressIndicator(
                              strokeWidth: 3,
                              color: _green,
                            ),
                          )
                        : Icon(
                            icon,
                            size: size * 0.42,
                            color: fill == null ? _ink : Colors.white,
                          ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- the paragraph

enum _Language { english, both, vietnamese }

/// The paragraph on its own screen: English with the phrases marked, English
/// with Vietnamese, or Vietnamese only; a button to hear it; and, on a fresh
/// lesson, saving.
class _ParagraphView extends ConsumerStatefulWidget {
  const _ParagraphView({
    required this.lesson,
    required this.create,
    required this.saved,
    required this.bottomInset,
    required this.onClose,
    required this.onOpenObject,
  });

  final Lesson lesson;

  /// Set when the lesson can still be saved.
  final CreateState? create;
  final bool saved;
  final double bottomInset;
  final VoidCallback onClose;
  final ValueChanged<String> onOpenObject;

  @override
  ConsumerState<_ParagraphView> createState() => _ParagraphViewState();
}

class _ParagraphViewState extends ConsumerState<_ParagraphView> {
  _Language _language = _Language.english;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _link(String objectId) {
    final recognizer = TapGestureRecognizer()
      ..onTap = () => widget.onOpenObject(objectId);
    _recognizers.add(recognizer);
    return recognizer;
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final lesson = widget.lesson;
    final pad = MediaQuery.paddingOf(context);
    final playing =
        ref.watch(playingPhraseProvider) == 'paragraph-${lesson.id}';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: const Color(0xFFF6F8F5),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(4, pad.top + 4, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Quay lại ảnh',
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.arrow_back_rounded),
                    style: IconButton.styleFrom(fixedSize: const Size(44, 44)),
                  ),
                  const Expanded(
                    child: Text(
                      'Đoạn văn của bạn',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SegmentedButton<_Language>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: _Language.english,
                    label: Text('Tiếng Anh'),
                  ),
                  ButtonSegment(value: _Language.both, label: Text('Song ngữ')),
                  ButtonSegment(
                    value: _Language.vietnamese,
                    label: Text('Tiếng Việt'),
                  ),
                ],
                selected: {_language},
                onSelectionChanged: (s) => setState(() => _language = s.first),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  if (lesson.stale)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Đoạn văn cũ chưa khớp với các đồ vật còn lại.',
                        style: TextStyle(
                          color: Color(0xFF9B3B1F),
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ..._body(lesson),
                ],
              ),
            ),
            Material(
              color: Colors.white,
              elevation: 8,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  10,
                  16,
                  10 + widget.bottomInset,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonalIcon(
                        key: const Key('listen-paragraph'),
                        onPressed: () => togglePhrasePlayback(
                          context,
                          ref,
                          'paragraph-${lesson.id}',
                          lesson.paragraph.english,
                        ),
                        icon: ValueListenableBuilder<bool>(
                          valueListenable: ref
                              .read(speechServiceProvider)
                              .waiting,
                          builder: (context, busy, _) => busy && playing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Icon(
                                  playing
                                      ? Icons.stop_rounded
                                      : Icons.volume_up_outlined,
                                ),
                        ),
                        label: Text(playing ? 'Dừng' : 'Nghe cả đoạn'),
                      ),
                    ),
                    if (widget.saved) ...[
                      const SizedBox(height: 8),
                      const _SavedActions(),
                    ] else if (widget.create != null) ...[
                      const SizedBox(height: 8),
                      _SavePill(
                        create: widget.create!,
                        lesson: lesson,
                        wide: true,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(Lesson lesson) {
    const base = TextStyle(fontSize: 19, height: 1.6, color: _ink);
    switch (_language) {
      case _Language.english:
        return [
          Text.rich(
            TextSpan(
              style: base,
              children: [
                for (final part in lesson.linkedParagraph())
                  if (part.bold && part.objectId != null)
                    TextSpan(
                      text: part.text,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        backgroundColor: Color(0xFFFFF1C2),
                      ),
                      recognizer: _link(part.objectId!),
                    )
                  else
                    TextSpan(text: part.text),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Chạm một cụm in đậm để xem đồ vật của nó.',
            style: TextStyle(color: _muted, fontSize: 14),
          ),
        ];
      case _Language.both:
        return [
          for (final s in lesson.paragraph.sentences)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.english, style: base),
                  Text(
                    s.ipa,
                    style: const TextStyle(color: _muted, fontSize: 14),
                  ),
                  Text(
                    s.vietnamese,
                    style: const TextStyle(color: _muted, fontSize: 17),
                  ),
                ],
              ),
            ),
        ];
      case _Language.vietnamese:
        return [
          for (final s in lesson.paragraph.sentences)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(s.vietnamese, style: base),
            ),
        ];
    }
  }
}

// ---------------------------------------------------------------- top controls

class ViewerRoundButton extends StatelessWidget {
  const ViewerRoundButton({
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
      backgroundColor: const Color(0xA80E1511),
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white38,
      fixedSize: const Size(44, 44),
    ),
  );
}

/// The one action that matters on a fresh lesson, where iOS people look for it:
/// top right. It saves, or, after an object was removed, first rebuilds the
/// paragraph that no longer matches.
class _SavePill extends ConsumerWidget {
  const _SavePill({
    required this.create,
    required this.lesson,
    this.wide = false,
  });
  final CreateState create;
  final Lesson lesson;

  /// A full-width button (on the paragraph screen) instead of the short pill.
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    final stale = lesson.stale && lesson.retainedObjects.isNotEmpty;
    final empty = lesson.retainedObjects.isEmpty;
    final label = stale
        ? (wide ? 'Tạo lại đoạn văn' : 'Tạo lại')
        : create.working
        ? 'Đang lưu…'
        : wide
        ? 'Lưu vào thư viện'
        : 'Lưu · ${lesson.selectedPhrases.length}';
    return Semantics(
      label: stale
          ? 'Tạo lại đoạn văn'
          : 'Lưu bài học, ${lesson.selectedPhrases.length} cụm',
      excludeSemantics: true,
      button: true,
      child: FilledButton.icon(
        onPressed: create.working || empty
            ? null
            : stale
            ? controller.regenerateParagraph
            : controller.save,
        icon: Icon(
          stale ? Icons.refresh : Icons.bookmark_add_outlined,
          size: 20,
        ),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF2F8F67),
          foregroundColor: Colors.white,
          fixedSize: Size.fromHeight(wide ? 48 : 44),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// After saving: confirmation and the two ways on.
class _SavedActions extends ConsumerWidget {
  const _SavedActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: null,
                icon: Icon(Icons.check_circle_outline),
                label: Text('Đã lưu'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => context.go('/library'),
                child: const Text('Xem trong thư viện'),
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: controller.reset,
          child: const Text('Tạo bài khác'),
        ),
      ],
    );
  }
}
