import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/lesson.dart';
import '../services/image_service.dart';
import '../services/lesson_generator.dart';
import '../state/lesson_controller.dart';
import '../state/study_controller.dart';
import 'screens.dart';

/// Where a normalised box lands inside an image shown at [size].
Rect boxRect(NormBox box, Size size) => Rect.fromLTWH(
  box.left * size.width,
  box.top * size.height,
  box.width * size.width,
  box.height * size.height,
);

const _ink = Color(0xFF203D32);
const _muted = Color(0xFF66726B);

bool _slow(WidgetRef ref) =>
    ref.watch(studyProvider).asData?.value.data.slowSpeech ?? false;

/// Prototype honesty: until a real vision provider is plugged in, the lesson
/// is fixed sample content and must not look like analysis of the photo.
class MockNotice extends ConsumerWidget {
  const MockNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(lessonGeneratorProvider) is! MockLessonGenerator) {
      return const SizedBox.shrink();
    }
    return const MessageCard(
      message:
          'Bản thử: bài học là nội dung mẫu cố định, chưa phân tích ảnh của bạn. '
          'Nghĩa và IPA chưa được người duyệt.',
    );
  }
}

class ListenText extends ConsumerWidget {
  const ListenText({
    required this.keyId,
    required this.text,
    this.label = 'Nghe',
    this.compact = false,
    super.key,
  });

  final String keyId;
  final String text;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(playingPhraseProvider) == keyId;
    final slow = _slow(ref);
    Future<void> onPressed() async {
      final message = await ref
          .read(playingPhraseProvider.notifier)
          .toggleText(keyId, text, slow);
      if (message != null && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }

    final icon = Icon(playing ? Icons.stop_rounded : Icons.volume_up_outlined);
    if (compact) {
      return IconButton.filledTonal(
        tooltip: playing ? 'Dừng' : '$label: $text',
        onPressed: onPressed,
        icon: icon,
      );
    }
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      icon: icon,
      label: Text(playing ? 'Dừng' : label),
    );
  }
}

// ---------------------------------------------------------------- create

class CreateLessonScreen extends ConsumerWidget {
  const CreateLessonScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(createLessonProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tạo bài từ ảnh'),
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
      ),
      body: SafeArea(
        child: switch (state.stage) {
          CreateStage.idle => _PickStep(state: state),
          CreateStage.previewing ||
          CreateStage.failed => _PreviewStep(state: state),
          CreateStage.generating => const _GeneratingStep(),
          CreateStage.result => LessonView(
            lesson: state.lesson!,
            editable: true,
            create: state,
          ),
        },
      ),
    );
  }
}

class _PickButtons extends ConsumerWidget {
  const _PickButtons({required this.state});
  final CreateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.message != null && state.stage != CreateStage.failed)
          MessageCard(message: state.message!, isError: true),
        if (state.permissionDenied != null) ...[
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse('app-settings:')),
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Mở Cài đặt'),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton.icon(
          onPressed: () => controller.pick(PhotoSource.camera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(
            state.stage == CreateStage.idle ? 'Chụp ảnh' : 'Chụp lại',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => controller.pick(PhotoSource.gallery),
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Chọn ảnh có sẵn'),
        ),
      ],
    );
  }
}

class _PickStep extends StatelessWidget {
  const _PickStep({required this.state});
  final CreateState state;

  @override
  Widget build(BuildContext context) => PageContent(
    children: [
      const SizedBox(height: 16),
      const Text(
        'Chụp một góc quen thuộc.',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: _ink,
        ),
      ),
      const SizedBox(height: 10),
      const Text(
        'Bàn làm việc, bếp hay phòng khách đều được. App sẽ gợi ý vài đồ vật '
        'cùng các cụm tiếng Anh hay đi với chúng.',
        style: TextStyle(fontSize: 16, height: 1.5, color: _muted),
      ),
      const SizedBox(height: 20),
      const MockNotice(),
      _PickButtons(state: state),
      const SizedBox(height: 16),
      const Text(
        'Chỉ khi bạn nhấn "Tạo bài học" ở bước sau, ảnh mới được dùng để tạo '
        'nội dung. Chọn lại ảnh không tốn lượt tạo.',
        style: TextStyle(color: _muted, fontSize: 13, height: 1.5),
      ),
    ],
  );
}

class _PreviewStep extends ConsumerWidget {
  const _PreviewStep({required this.state});
  final CreateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failed = state.stage == CreateStage.failed;
    return PageContent(
      children: [
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: _PhotoFile(path: state.imagePath!, fit: BoxFit.contain),
          ),
        ),
        const SizedBox(height: 16),
        if (failed) MessageCard(message: state.message!, isError: true),
        const MockNotice(),
        const Text(
          'Ảnh này sẽ được gửi tới dịch vụ AI để nhận diện đồ vật khi bạn nhấn '
          '"Tạo bài học". Không nhận diện danh tính người trong ảnh.',
          style: TextStyle(color: _muted, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 16),
        if (state.quota != null) ...[
          Text(
            'Còn ${state.quota!.remaining}/${state.quota!.limit} '
            'lượt tạo bài hôm nay.',
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
          const SizedBox(height: 12),
        ],
        // After a failure the same photo cannot recover from (no allowance
        // left, no object found) only picking another photo makes sense.
        if (!failed || state.retryable) ...[
          FilledButton.icon(
            onPressed: ref.read(createLessonProvider.notifier).confirm,
            icon: Icon(failed ? Icons.refresh : Icons.auto_awesome_outlined),
            label: Text(failed ? 'Thử lại' : 'Tạo bài học'),
          ),
          const SizedBox(height: 12),
        ],
        _PickButtons(state: state),
      ],
    );
  }
}

class _GeneratingStep extends StatelessWidget {
  const _GeneratingStep();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 20),
          Text(
            'Đang tạo bài học từ ảnh của bạn…',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 8),
          Text(
            'Vui lòng giữ màn hình này mở.',
            style: TextStyle(color: _muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _PhotoFile extends StatelessWidget {
  const _PhotoFile({required this.path, required this.fit});
  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.file(
    File(path),
    fit: fit,
    errorBuilder: (_, _, _) => Container(
      height: 180,
      color: const Color(0xFFE6EBDC),
      alignment: Alignment.center,
      child: const Icon(Icons.image_not_supported_outlined, size: 40),
    ),
  );
}

// ------------------------------------------------------------ lesson view

/// Photo with tappable labels, word/phrase cards and the paragraph. Used for
/// a freshly generated lesson (editable) and for a saved one (read only).
class LessonView extends ConsumerStatefulWidget {
  const LessonView({
    required this.lesson,
    required this.editable,
    this.create,
    super.key,
  });

  final Lesson lesson;
  final bool editable;
  final CreateState? create;

  @override
  ConsumerState<LessonView> createState() => _LessonViewState();
}

class _LessonViewState extends ConsumerState<LessonView> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final create = widget.create;
    final controller = ref.read(createLessonProvider.notifier);
    final objects = lesson.retainedObjects;
    final selected = objects.where((o) => o.id == _selectedId).firstOrNull;
    final busy = create?.working ?? false;

    return PageContent(
      children: [
        const SizedBox(height: 8),
        if (widget.editable) const MockNotice(),
        _LabelledPhoto(
          lesson: lesson,
          selectedId: selected?.id,
          onSelect: (id) => setState(() => _selectedId = id),
        ),
        const SizedBox(height: 12),
        if (objects.isEmpty)
          const MessageCard(
            message:
                'Không còn đồ vật nào phù hợp. Hãy chọn một ảnh khác để tạo bài.',
          )
        else ...[
          const Text(
            'Chạm một đồ vật để xem từ và cụm',
            style: TextStyle(color: _muted, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in objects)
                ChoiceChip(
                  label: Text(o.word),
                  selected: o.id == selected?.id,
                  onSelected: (_) => setState(
                    () => _selectedId = o.id == _selectedId ? null : o.id,
                  ),
                ),
            ],
          ),
        ],
        if (selected != null) ...[
          const SizedBox(height: 12),
          _ObjectCard(
            object: selected,
            editable: widget.editable && !(create?.saved ?? false) && !busy,
            onRemove: () {
              controller.removeObject(selected.id);
              setState(() => _selectedId = null);
            },
            onToggle: controller.setPhraseSelected,
          ),
        ],
        const SizedBox(height: 16),
        if (objects.isNotEmpty) _ParagraphCard(lesson: lesson),
        if (widget.editable && create != null) ...[
          const SizedBox(height: 16),
          if (create.message != null)
            MessageCard(message: create.message!, isError: true),
          _EditActions(create: create, lesson: lesson),
        ],
      ],
    );
  }
}

class _LabelledPhoto extends StatefulWidget {
  const _LabelledPhoto({
    required this.lesson,
    required this.selectedId,
    required this.onSelect,
  });

  final Lesson lesson;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  State<_LabelledPhoto> createState() => _LabelledPhotoState();
}

class _LabelledPhotoState extends State<_LabelledPhoto> {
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
    _stream = FileImage(
      File(widget.lesson.imagePath),
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: size == null
          // Until the real size is known no label is drawn, so a box can
          // never sit on the wrong spot; the chip list below still works.
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: _PhotoFile(
                path: widget.lesson.imagePath,
                fit: BoxFit.contain,
              ),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: Center(
                child: AspectRatio(
                  aspectRatio: size.width / size.height,
                  child: LayoutBuilder(
                    builder: (context, box) => Stack(
                      fit: StackFit.expand,
                      children: [
                        _PhotoFile(
                          path: widget.lesson.imagePath,
                          fit: BoxFit.fill,
                        ),
                        for (final o in widget.lesson.retainedObjects)
                          _label(o, Size(box.maxWidth, box.maxHeight)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
    return photo;
  }

  Widget _label(LessonObject object, Size area) {
    final rect = boxRect(object.box, area);
    final active = object.id == widget.selectedId;
    final color = active ? const Color(0xFFB65B32) : const Color(0xFF284E40);
    return Positioned.fromRect(
      rect: rect,
      child: Semantics(
        button: true,
        selected: active,
        label: '${object.word}, ${object.wordMeaning}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onSelect(object.id),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: color, width: active ? 3 : 2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: color,
                child: Text(
                  object.word,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ObjectCard extends StatelessWidget {
  const _ObjectCard({
    required this.object,
    required this.editable,
    required this.onRemove,
    required this.onToggle,
  });

  final LessonObject object;
  final bool editable;
  final VoidCallback onRemove;
  final void Function(String phraseId, bool selected) onToggle;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  object.word,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: _ink,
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
          Text(object.wordIpa, style: const TextStyle(color: _muted)),
          const SizedBox(height: 4),
          Text(object.wordMeaning),
          const Divider(height: 28),
          for (final phrase in object.phrases)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (editable)
                    Checkbox(
                      value: phrase.selected,
                      semanticLabel: 'Chọn cụm ${phrase.english} để học',
                      onChanged: (v) => onToggle(phrase.id, v ?? false),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          phrase.english,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          phrase.ipa,
                          style: const TextStyle(color: _muted, fontSize: 14),
                        ),
                        Text(phrase.meaning),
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
          if (editable)
            TextButton.icon(
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Bỏ đồ vật này'),
            ),
        ],
      ),
    ),
  );
}

class _ParagraphCard extends StatelessWidget {
  const _ParagraphCard({required this.lesson});
  final Lesson lesson;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ĐOẠN VĂN',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.6,
              color: Color(0xFF778078),
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 18, height: 1.5, color: _ink),
              children: [
                for (final part in lesson.highlightedParagraph())
                  TextSpan(
                    text: part.text,
                    style: part.bold
                        ? const TextStyle(fontWeight: FontWeight.w800)
                        : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (lesson.stale)
            const Text(
              'Đoạn văn cũ chưa khớp với các đồ vật còn lại.',
              style: TextStyle(color: Color(0xFF9B3B1F)),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: ListenText(
              keyId: 'paragraph-${lesson.id}',
              text: lesson.paragraph.english,
              label: 'Nghe cả đoạn',
            ),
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
                        Text(s.vietnamese),
                        Text(
                          s.ipa,
                          style: const TextStyle(color: _muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _EditActions extends ConsumerWidget {
  const _EditActions({required this.create, required this.lesson});
  final CreateState create;
  final Lesson lesson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(createLessonProvider.notifier);
    if (create.saved) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Đã lưu'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.go('/library'),
            child: const Text('Xem trong thư viện'),
          ),
          TextButton(
            onPressed: controller.reset,
            child: const Text('Tạo bài khác'),
          ),
        ],
      );
    }
    final chosen = lesson.selectedPhrases.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lesson.stale || lesson.retainedObjects.isEmpty) ...[
          if (lesson.retainedObjects.isNotEmpty)
            FilledButton.icon(
              onPressed: create.working ? null : controller.regenerateParagraph,
              icon: const Icon(Icons.refresh),
              label: const Text('Tạo lại đoạn văn'),
            ),
        ] else
          FilledButton.icon(
            onPressed: create.working ? null : controller.save,
            icon: const Icon(Icons.bookmark_add_outlined),
            label: Text(
              create.working ? 'Đang lưu…' : 'Lưu bài học ($chosen cụm)',
            ),
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: create.working ? null : controller.backToPreview,
          child: const Text('Chọn ảnh khác'),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- library

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Bài học của bạn')),
    bottomNavigationBar: const AppNavigation(index: 1),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () {
        ref.read(createLessonProvider.notifier).reset();
        context.push('/create');
      },
      icon: const Icon(Icons.add_a_photo_outlined),
      label: const Text('Tạo bài'),
    ),
    body: SafeArea(
      child: StudyBody(
        builder: (state) {
          final lessons = state.data.lessons;
          if (lessons.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Chưa có bài học nào.\nChụp một góc quen thuộc để bắt đầu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
              ),
            );
          }
          return PageContent(
            children: [
              const SizedBox(height: 8),
              if (state.error != null)
                MessageCard(message: state.error!, isError: true),
              for (final lesson in lessons)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    onTap: () => context.push('/lesson/${lesson.id}'),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 64,
                        height: 64,
                        child: _PhotoFile(
                          path: lesson.imagePath,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    title: Text(
                      lesson.retainedObjects.map((o) => o.word).join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${_date(lesson.createdAt)} · '
                      '${lesson.selectedPhrases.length} cụm đã chọn',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class LessonDetailScreen extends ConsumerWidget {
  const LessonDetailScreen({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('Bài học'),
      leading: IconButton(
        tooltip: 'Về thư viện',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => context.go('/library'),
      ),
      actions: [
        IconButton(
          tooltip: 'Xóa bài học',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _confirmDelete(context, ref),
        ),
      ],
    ),
    body: SafeArea(
      child: StudyBody(
        builder: (state) {
          final lesson = state.data.lessons
              .where((l) => l.id == id)
              .firstOrNull;
          if (lesson == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Bài học này không còn nữa.'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.go('/library'),
                      child: const Text('Về thư viện'),
                    ),
                  ],
                ),
              ),
            );
          }
          return LessonView(lesson: lesson, editable: false);
        },
      ),
    ),
  );

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa bài học?'),
        content: const Text(
          'Ảnh, đoạn văn và các cụm chỉ thuộc bài này sẽ bị xóa khỏi máy, '
          'kể cả khỏi widget. Cụm còn thuộc bài khác sẽ được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final deleted = await ref.read(studyProvider.notifier).deleteLesson(id);
    if (deleted && context.mounted) context.go('/library');
  }
}
