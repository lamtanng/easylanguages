import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/lesson.dart';
import '../state/lesson_controller.dart';
import 'lesson_screens.dart' show ListenText, MockNotice, togglePhrasePlayback;
import 'point_labels.dart';
import 'screens.dart' show MessageCard;

const _ink = Color(0xFF1F3A2F);
const _muted = Color(0xFF4F5B54);
const _green = Color(0xFF244A3C);
const _tint = Color(0xFFF1F5F1);
const _stageBackground = Color(0xFF0E1511);

enum _Tab { phrases, paragraph }

/// A lesson as a photo viewer: the picture fills the screen and a sheet slides
/// over it. The sheet has one page per object (swipe sideways) with its two
/// phrases, and a tab with the paragraph, where a tap on a bold phrase opens
/// the object it belongs to. If the sheet would cover the chosen dot, the photo
/// moves up until it does not. Used for a fresh lesson (editable, with a save
/// bar) and for a saved one (read only).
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

  /// Opens on the paragraph tab, e.g. right after the learner went through
  /// every phrase.
  final bool startOnParagraph;

  /// Extra buttons for the top row (e.g. delete on a saved lesson).
  final List<Widget> actions;

  @override
  ConsumerState<LessonViewer> createState() => _LessonViewerState();
}

class _LessonViewerState extends ConsumerState<LessonViewer> {
  late String? _selectedId = widget.lesson.retainedObjects.firstOrNull?.id;

  /// With many objects only the chosen one gets a tag, so the photo stays
  /// readable; the others are plain dots.
  late TagMode _tagMode = widget.lesson.retainedObjects.length > 5
      ? TagMode.selected
      : TagMode.all;
  late _Tab _tab = widget.startOnParagraph ? _Tab.paragraph : _Tab.phrases;
  late bool _full = widget.startOnParagraph;
  double? _dragHeight;
  Size? _imageSize;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    final size = Size(
      info.image.width.toDouble(),
      info.image.height.toDouble(),
    );
    if (mounted && size != _imageSize) setState(() => _imageSize = size);
  }, onError: (_, _) {});
  final PageController _pages = PageController();
  bool _pageLock = false;
  final List<TapGestureRecognizer> _recognizers = [];

  List<LessonObject> get _objects => widget.lesson.retainedObjects;
  LessonObject? get _selected =>
      _objects.where((o) => o.id == _selectedId).firstOrNull;
  int get _index =>
      math.max(0, _objects.indexWhere((o) => o.id == _selectedId));
  bool get _canEdit =>
      widget.editable &&
      !(widget.create?.saved ?? false) &&
      !(widget.create?.working ?? false);

  @override
  void initState() {
    super.initState();
    _resolveImage();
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
    final before = old.lesson.retainedObjects.map((o) => o.id).toList();
    final now = _objects.map((o) => o.id).toList();
    if (before.join(',') == now.join(',')) return;
    // An object was removed: keep a valid selection and show its page.
    if (_selected == null) _selectedId = _objects.firstOrNull?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients && _objects.isNotEmpty) {
        _pages.jumpToPage(_index);
      }
    });
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _pages.dispose();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------- geometry

  double _peekHeight(double viewHeight) => (viewHeight * 0.45)
      .clamp(340.0, math.max(340.0, viewHeight * 0.6))
      .toDouble();

  /// Large enough to read the paragraph, but never over the controls at the top.
  double _fullHeight(double viewHeight, double topInset) =>
      math.max(_peekHeight(viewHeight), viewHeight - topInset - 56);

  /// The photo, as large as fits the screen, under the sheet. When the sheet
  /// would cover the chosen dot the photo moves up until it does not.
  Rect? _stageRect(
    Size view,
    double sheetHeight,
    double topSafe,
    bool reading,
  ) {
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
    if (selected != null && !reading) {
      final y = top + selected.anchor.y * h;
      final limit = sheetTop - 96;
      if (y > limit) top -= y - limit;
    }
    top = math.max(top, -(h - 140));
    return Rect.fromLTWH((view.width - w) / 2, top, w, h);
  }

  // ------------------------------------------------------------- actions

  Future<void> _select(String id, {bool fromPager = false}) async {
    if (!_objects.any((o) => o.id == id)) return;
    setState(() {
      _selectedId = id;
      if (_tab != _Tab.phrases) {
        _tab = _Tab.phrases;
        _full = false;
        _dragHeight = null;
      }
    });
    if (fromPager || !_pages.hasClients) return;
    _pageLock = true;
    try {
      await _pages.animateToPage(
        _index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } finally {
      _pageLock = false;
    }
  }

  void _step(int delta) {
    final next = _index + delta;
    if (next >= 0 && next < _objects.length) _select(_objects[next].id);
  }

  void _setTab(_Tab tab) => setState(() {
    _tab = tab;
    // Reading the paragraph needs room; looking at an object needs the photo.
    _full = tab == _Tab.paragraph;
    _dragHeight = null;
  });

  void _cycleTags() => setState(() {
    _tagMode = TagMode.values[(_tagMode.index + 1) % TagMode.values.length];
  });

  void _dragSheet(DragUpdateDetails d, double peek, double full, double now) {
    setState(() {
      _dragHeight = ((_dragHeight ?? now) - d.delta.dy).clamp(peek, full);
    });
  }

  void _endDrag(DragEndDetails d, double peek, double full) {
    // The height as it is now (a fast drag can end before the last rebuild).
    final now = _dragHeight ?? (_full ? full : peek);
    final velocity = d.primaryVelocity ?? 0;
    final open = velocity < -400
        ? true
        : velocity > 400
        ? false
        : now > (peek + full) / 2;
    setState(() {
      _dragHeight = null;
      _full = open;
    });
  }

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final view = Size(box.maxWidth, box.maxHeight);
        final pad = MediaQuery.paddingOf(context);
        final peek = _peekHeight(view.height);
        final full = _fullHeight(view.height, pad.top);
        final sheetHeight = (_dragHeight ?? (_full ? full : peek))
            .clamp(peek, math.max(peek, full))
            .toDouble();
        final reading = sheetHeight >= (peek + full) / 2 - 1;
        final dragging = _dragHeight != null;
        final rect = _stageRect(view, sheetHeight, pad.top, reading);
        final create = widget.create;
        final saved = create?.saved ?? false;
        final showSave = widget.editable && create != null && !saved;
        final canChangePhoto = showSave && !create.working;
        final duration = dragging
            ? Duration.zero
            : const Duration(milliseconds: 280);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: ColoredBox(
            color: _stageBackground,
            child: Stack(
              children: [
                if (rect != null)
                  AnimatedPositioned(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    height: rect.height,
                    child: AnimatedOpacity(
                      duration: duration,
                      opacity: reading ? 0.35 : 1,
                      child: _Stage(
                        path: widget.lesson.imagePath,
                        objects: _objects,
                        selectedId: _selectedId,
                        mode: reading ? TagMode.hidden : _tagMode,
                        onSelect: _select,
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
                                  if (!reading) ...[
                                    _TagModeButton(
                                      mode: _tagMode,
                                      onTap: _cycleTags,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  for (final action in widget.actions) ...[
                                    action,
                                    const SizedBox(width: 8),
                                  ],
                                  if (showSave)
                                    _SavePill(
                                      create: create,
                                      lesson: widget.lesson,
                                    ),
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
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: AnimatedContainer(
                      key: const Key('lesson-sheet'),
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      height: sheetHeight,
                      child: Material(
                        color: Colors.white,
                        elevation: 14,
                        shadowColor: Colors.black,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            _Handle(
                              onTap: () => setState(() {
                                _full = !_full;
                                _dragHeight = null;
                              }),
                              onDrag: (d) =>
                                  _dragSheet(d, peek, full, sheetHeight),
                              onEnd: (d) => _endDrag(d, peek, full),
                            ),
                            _Tabs(tab: _tab, onTab: _setTab),
                            Expanded(
                              child: IndexedStack(
                                index: _tab.index,
                                children: [_phrasesTab(), _paragraphTab()],
                              ),
                            ),
                            if (saved)
                              _SavedBar(bottomInset: pad.bottom)
                            else
                              SizedBox(height: pad.bottom),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------- tabs

  Widget _phrasesTab() {
    final objects = _objects;
    if (objects.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: MessageCard(
          message:
              'Không còn đồ vật nào phù hợp. Hãy chọn một ảnh khác để tạo bài.',
        ),
      );
    }
    return PageView.builder(
      controller: _pages,
      itemCount: objects.length,
      onPageChanged: (i) {
        if (!_pageLock && i < _objects.length) {
          _select(_objects[i].id, fromPager: true);
        }
      },
      // One page per object: its own key keeps a page's scroll position with
      // that object, instead of handing it to whichever object takes its place.
      findChildIndexCallback: (key) {
        final index = objects.indexWhere((o) => ValueKey(o.id) == key);
        return index < 0 ? null : index;
      },
      itemBuilder: (context, i) => _ObjectPage(
        key: ValueKey(objects[i].id),
        object: objects[i],
        position: i,
        total: objects.length,
        editable: _canEdit,
        onPrevious: i > 0 ? () => _step(-1) : null,
        onNext: i < objects.length - 1 ? () => _step(1) : null,
      ),
    );
  }

  Widget _paragraphTab() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final lesson = widget.lesson;
    final spans = <InlineSpan>[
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
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ListenText(
            keyId: 'paragraph-${lesson.id}',
            text: lesson.paragraph.english,
            label: 'Nghe cả đoạn',
          ),
        ),
        const SizedBox(height: 12),
        if (lesson.stale)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Đoạn văn cũ chưa khớp với các đồ vật còn lại.',
              style: TextStyle(color: Color(0xFF9B3B1F), fontSize: 15),
            ),
          ),
        Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 19, height: 1.6, color: _ink),
            children: spans,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Chạm một cụm in đậm để xem đồ vật của nó.',
          style: TextStyle(color: _muted, fontSize: 14),
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Bản dịch và IPA'),
          children: [
            for (final s in lesson.paragraph.sentences)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.vietnamese, style: const TextStyle(fontSize: 16)),
                      Text(
                        s.ipa,
                        style: const TextStyle(color: _muted, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  TapGestureRecognizer _link(String objectId) {
    final recognizer = TapGestureRecognizer()..onTap = () => _select(objectId);
    _recognizers.add(recognizer);
    return recognizer;
  }
}

// ---------------------------------------------------------------- the photo

class _Stage extends StatelessWidget {
  const _Stage({
    required this.path,
    required this.objects,
    required this.selectedId,
    required this.mode,
    required this.onSelect,
  });

  final String path;
  final List<LessonObject> objects;
  final String? selectedId;
  final TagMode mode;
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
        mode: mode,
        onSelect: onSelect,
      ),
    ],
  );
}

class _TagModeButton extends StatelessWidget {
  const _TagModeButton({required this.mode, required this.onTap});
  final TagMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (mode) {
      TagMode.all => (Icons.label_outline, 'Nhãn: tất cả'),
      TagMode.selected => (Icons.adjust, 'Nhãn: đang chọn'),
      TagMode.hidden => (Icons.visibility_off_outlined, 'Nhãn: ẩn'),
    };
    return ViewerRoundButton(icon: icon, tooltip: label, onTap: onTap);
  }
}

// ---------------------------------------------------------------- the sheet

class _Handle extends StatelessWidget {
  const _Handle({
    required this.onTap,
    required this.onDrag,
    required this.onEnd,
  });
  final VoidCallback onTap;
  final GestureDragUpdateCallback onDrag;
  final GestureDragEndCallback onEnd;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Kéo để mở rộng hoặc thu nhỏ',
    child: GestureDetector(
      key: const Key('sheet-handle'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onVerticalDragUpdate: onDrag,
      onVerticalDragEnd: onEnd,
      child: SizedBox(
        height: 28,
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
  );
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.onTab});
  final _Tab tab;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
    child: Row(
      children: [
        Expanded(
          child: _TabButton(
            label: 'Cụm từ',
            selected: tab == _Tab.phrases,
            onTap: () => onTab(_Tab.phrases),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _TabButton(
            label: 'Đoạn văn',
            selected: tab == _Tab.paragraph,
            onTap: () => onTab(_Tab.paragraph),
          ),
        ),
      ],
    ),
  );
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? _green : _tint,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : _ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------- an object page

class _ObjectPage extends ConsumerWidget {
  const _ObjectPage({
    required this.object,
    required this.position,
    required this.total,
    required this.editable,
    required this.onPrevious,
    required this.onNext,
    super.key,
  });

  final LessonObject object;
  final int position;
  final int total;
  final bool editable;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        // The word is only the way in; the phrases are what is learned.
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: object.word,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    TextSpan(
                      text: '   ${object.wordIpa}',
                      style: const TextStyle(color: _muted, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
            ListenText(
              keyId: 'word-${object.id}',
              text: object.word,
              label: 'Nghe từ',
              compact: true,
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                object.wordMeaning,
                style: const TextStyle(fontSize: 15, color: _muted),
              ),
            ),
            _StepButton(
              icon: Icons.chevron_left,
              tooltip: 'Đồ vật trước',
              onTap: onPrevious,
            ),
            Text(
              '${position + 1} / $total',
              style: const TextStyle(
                color: _muted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            _StepButton(
              icon: Icons.chevron_right,
              tooltip: 'Đồ vật tiếp theo',
              onTap: onNext,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final phrase in object.phrases)
          _PhraseCard(
            phrase: phrase,
            editable: editable,
            onToggle: (v) => controller.setPhraseSelected(phrase.id, v),
          ),
        if (editable)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => controller.removeObject(object.id),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Bỏ đồ vật này'),
            ),
          ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    icon: Icon(icon),
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    padding: EdgeInsets.zero,
  );
}

/// One phrase: big and easy to read, with the Vietnamese meaning right under
/// it. Tapping the whole card plays it.
class _PhraseCard extends ConsumerWidget {
  const _PhraseCard({
    required this.phrase,
    required this.editable,
    required this.onToggle,
  });

  final LessonPhrase phrase;
  final bool editable;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: _tint,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => togglePhrasePlayback(
          context,
          ref,
          'phrase-${phrase.id}',
          phrase.english,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
          child: Row(
            children: [
              if (editable)
                Checkbox(
                  value: phrase.selected,
                  semanticLabel: 'Chọn cụm ${phrase.english} để học',
                  onChanged: (v) => onToggle(v ?? false),
                )
              else
                const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      phrase.english,
                      style: const TextStyle(
                        fontSize: 20,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    Text(
                      phrase.meaning,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        color: _ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: phrase.ipa,
                            style: const TextStyle(color: _muted),
                          ),
                          if (phrase.focus)
                            const TextSpan(
                              text: '   · Có trong đoạn văn',
                              style: TextStyle(
                                color: Color(0xFF2F6B4F),
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 14),
                    ),
                  ],
                ),
              ),
              ListenText(
                keyId: 'phrase-${phrase.id}',
                text: phrase.english,
                label: 'Nghe cụm',
                compact: true,
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
  const _SavePill({required this.create, required this.lesson});
  final CreateState create;
  final Lesson lesson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    final stale = lesson.stale && lesson.retainedObjects.isNotEmpty;
    final empty = lesson.retainedObjects.isEmpty;
    // Short on screen (the top row is narrow); read out in full.
    final label = stale
        ? 'Tạo lại'
        : create.working
        ? 'Đang lưu…'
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
          fixedSize: const Size.fromHeight(44),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// After saving: confirmation and the two ways on.
class _SavedBar extends ConsumerWidget {
  const _SavedBar({required this.bottomInset});
  final double bottomInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    return Material(
      color: Colors.white,
      elevation: 8,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottomInset),
        child: Column(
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
        ),
      ),
    );
  }
}
