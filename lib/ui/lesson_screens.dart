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
import 'lesson_viewer.dart';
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

/// Starts or stops speaking [text]; if it cannot, the reason is shown in a
/// snack bar. Shared by the listen buttons and by whole cards that play on tap.
Future<void> togglePhrasePlayback(
  BuildContext context,
  WidgetRef ref,
  String keyId,
  String text,
) async {
  final message = await ref
      .read(playingPhraseProvider.notifier)
      .toggleText(keyId, text, _slow(ref));
  if (message != null && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
    Future<void> onPressed() => togglePhrasePlayback(context, ref, keyId, text);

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
    final back = IconButton(
      tooltip: 'Quay lại',
      icon: const Icon(Icons.arrow_back_rounded),
      onPressed: () => context.canPop() ? context.pop() : context.go('/'),
    );
    // A finished lesson is a full-screen photo; every other step is a page.
    if (state.stage == CreateStage.result) {
      return Scaffold(
        body: LessonViewer(
          lesson: state.lesson!,
          editable: true,
          create: state,
          onBack: () => context.canPop() ? context.pop() : context.go('/'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Tạo bài từ ảnh'), leading: back),
      body: SafeArea(
        child: switch (state.stage) {
          CreateStage.idle => _PickStep(state: state),
          CreateStage.previewing ||
          CreateStage.failed => _PreviewStep(state: state),
          _ => const _GeneratingStep(),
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
    body: StudyBody(
      builder: (state) {
        final lesson = state.data.lessons.where((l) => l.id == id).firstOrNull;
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
        return LessonViewer(
          lesson: lesson,
          editable: false,
          backTooltip: 'Về thư viện',
          onBack: () => context.go('/library'),
          actions: [
            ViewerRoundButton(
              icon: Icons.delete_outline,
              tooltip: 'Xóa bài học',
              onTap: () => _confirmDelete(context, ref),
            ),
          ],
        );
      },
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
