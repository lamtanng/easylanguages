import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/lesson.dart';
import '../domain/phrase.dart';
import '../state/lesson_controller.dart';
import '../state/study_controller.dart';
import 'onboarding.dart' show DemoPhoto;

class StudyBody extends ConsumerWidget {
  const StudyBody({required this.builder, super.key});
  final Widget Function(StudyState state) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(studyProvider)
      .when(
        data: builder,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.folder_off_outlined, size: 48),
                const SizedBox(height: 16),
                const Text(
                  'Chưa mở được bài đã lưu. Dữ liệu chưa bị xóa.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    ref.invalidate(repositoryProvider);
                    ref.invalidate(studyProvider);
                  },
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      );
}

class PageContent extends StatelessWidget {
  const PageContent({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

const _homeInk = Color(0xFF1F3A2F);
const _homeMuted = Color(0xFF4F5B54);
const _homeGreen = Color(0xFF244A3C);

void _startCapture(BuildContext context, WidgetRef ref) {
  ref.read(createLessonProvider.notifier).reset();
  context.push('/create');
}

/// One thing to do. With no lessons yet: take a photo. With lessons: the last
/// one first, a short list before it, and one button to make a new one.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      child: StudyBody(
        builder: (state) {
          final lessons = [...state.data.lessons]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        lessons.isEmpty ? 'Easy Languages' : 'Bài học',
                        style: TextStyle(
                          fontSize: lessons.isEmpty ? 20 : 28,
                          fontWeight: FontWeight.w800,
                          color: _homeInk,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cài đặt',
                      onPressed: () => context.push('/widget'),
                      icon: const Icon(Icons.settings_outlined),
                      style: IconButton.styleFrom(
                        fixedSize: const Size(48, 48),
                      ),
                    ),
                  ],
                ),
              ),
              if (state.error != null || state.widgetError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: MessageCard(
                    message: (state.error ?? state.widgetError)!,
                    isError: state.error != null,
                  ),
                ),
              Expanded(
                child: lessons.isEmpty
                    ? const _FirstHome()
                    : _LessonsHome(lessons: lessons),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('capture-button'),
                            onPressed: () => _startCapture(context, ref),
                            icon: Icon(
                              lessons.isEmpty
                                  ? Icons.photo_camera_outlined
                                  : Icons.add_rounded,
                            ),
                            label: Text(
                              lessons.isEmpty ? 'Chụp ảnh' : 'Chụp ảnh mới',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: _homeGreen,
                              foregroundColor: Colors.white,
                              fixedSize: const Size.fromHeight(56),
                              textStyle: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        if (lessons.isEmpty)
                          TextButton(
                            onPressed: () => context.push('/sample'),
                            child: const Text('Xem bài mẫu'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _FirstHome extends StatelessWidget {
  const _FirstHome();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 32),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 220, child: DemoPhoto(height: 200)),
            SizedBox(height: 28),
            Text(
              'Bài học đầu tiên của bạn',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: _homeInk,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Chụp một góc trong nhà để bắt đầu.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, height: 1.4, color: _homeMuted),
            ),
          ],
        ),
      ),
    ),
  );
}

String _lessonTitle(Lesson lesson) =>
    lesson.retainedObjects.map((o) => o.word).join(', ');

String _lessonCounts(Lesson lesson) =>
    '${lesson.retainedObjects.length} đồ vật · ${lesson.selectedPhrases.length} cụm';

class _LessonsHome extends StatelessWidget {
  const _LessonsHome({required this.lessons});
  final List<Lesson> lessons;

  @override
  Widget build(BuildContext context) {
    final latest = lessons.first;
    final earlier = lessons.skip(1).take(2).toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          children: [
            _LatestCard(lesson: latest),
            if (earlier.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 22, 4, 6),
                child: Text(
                  'Trước đó',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _homeMuted,
                  ),
                ),
              ),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < earlier.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 14, endIndent: 14),
                      _EarlierRow(lesson: earlier[i]),
                    ],
                  ],
                ),
              ),
            ],
            if (lessons.length > 3)
              Center(
                child: TextButton(
                  onPressed: () => context.push('/library'),
                  child: const Text('Xem tất cả'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _lessonPhoto(String path) => Image.file(
  File(path),
  fit: BoxFit.cover,
  errorBuilder: (_, _, _) => const ColoredBox(
    color: Color(0xFFE6EBDC),
    child: Icon(Icons.image_not_supported_outlined),
  ),
);

class _LatestCard extends StatelessWidget {
  const _LatestCard({required this.lesson});
  final Lesson lesson;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Mở bài gần nhất: ${_lessonTitle(lesson)}',
    excludeSemantics: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const Key('latest-lesson'),
        onTap: () => context.push('/lesson/${lesson.id}'),
        child: SizedBox(
          height: 240,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _lessonPhoto(lesson.imagePath),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x000E1511), Color(0xE60E1511)],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bài gần nhất',
                      style: TextStyle(
                        color: Color(0xD9FFFFFF),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _lessonTitle(lesson),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _lessonCounts(lesson),
                      style: const TextStyle(
                        color: Color(0xE6FFFFFF),
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _EarlierRow extends StatelessWidget {
  const _EarlierRow({required this.lesson});
  final Lesson lesson;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push('/lesson/${lesson.id}'),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 52,
              height: 52,
              child: _lessonPhoto(lesson.imagePath),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _lessonTitle(lesson),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _homeInk,
                  ),
                ),
                Text(
                  _lessonCounts(lesson),
                  style: const TextStyle(fontSize: 15, color: _homeMuted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: _homeMuted),
        ],
      ),
    ),
  );
}

/// The three sample phrases: something to try before taking a photo.
class SampleScreen extends ConsumerWidget {
  const SampleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Bài mẫu')),
    body: SafeArea(
      child: StudyBody(
        builder: (state) => PageContent(
          children: [
            const Text(
              '3 cụm mẫu · Tiếng Anh Mỹ',
              style: TextStyle(color: Color(0xFF66726B)),
            ),
            const SizedBox(height: 14),
            if (state.error != null)
              MessageCard(message: state.error!, isError: true),
            if (state.widgetError != null)
              MessageCard(message: state.widgetError!),
            for (final phrase in state.data.phrases)
              PhraseCard(phrase: phrase, state: state),
          ],
        ),
      ),
    ),
  );
}

class PhraseCard extends ConsumerWidget {
  const PhraseCard({
    required this.phrase,
    required this.state,
    this.showDetail = true,
    super.key,
  });
  final Phrase phrase;
  final StudyState state;
  final bool showDetail;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  phrase.context.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                    color: Color(0xFF778078),
                  ),
                ),
              ),
              IconButton(
                tooltip: phrase.saved
                    ? 'Bỏ lưu ${phrase.english}'
                    : 'Lưu ${phrase.english}',
                onPressed: state.busy
                    ? null
                    : () => ref
                          .read(studyProvider.notifier)
                          .setSaved(phrase.id, !phrase.saved),
                icon: Icon(
                  phrase.saved ? Icons.bookmark_rounded : Icons.bookmark_border,
                ),
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
          Text(
            phrase.english,
            style: const TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w700,
              color: Color(0xFF203D32),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            phrase.ipa,
            style: const TextStyle(fontSize: 16, color: Color(0xFF66726B)),
          ),
          const SizedBox(height: 9),
          Text(
            phrase.meaning,
            style: const TextStyle(fontSize: 16, height: 1.4),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ListenButton(phrase: phrase, slow: state.data.slowSpeech),
              if (phrase.saved && showDetail)
                TextButton(
                  onPressed: () => context.push('/phrase/${phrase.id}'),
                  child: const Text('Xem cụm'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

// Shared playback state makes selecting another phrase stop the previous one.
final playingPhraseProvider = NotifierProvider<PlayingPhrase, String?>(
  PlayingPhrase.new,
);

class PlayingPhrase extends Notifier<String?> {
  int _revision = 0;
  @override
  String? build() => null;

  Future<void> stop() async {
    _revision++;
    state = null;
    try {
      await ref.read(speechServiceProvider).stop();
    } catch (_) {
      // Losing an audio session must not prevent navigation or app suspension.
    }
  }

  Future<String?> toggle(Phrase phrase, bool slow) =>
      toggleText(phrase.id, phrase.english, slow);

  /// Plays [text] under [key]; pressing the same key again stops it, and
  /// starting another key stops the one before.
  Future<String?> toggleText(String key, String text, bool slow) async {
    final previous = state;
    final revision = ++_revision;
    state = null;
    final service = ref.read(speechServiceProvider);
    try {
      await service.stop();
      if (revision != _revision || !ref.mounted) return null;
      if (previous == key) return null;
      state = key;
      await service.speak(text, slow: slow);
    } catch (error) {
      if (revision == _revision) {
        return error is StateError
            ? error.message.toString()
            : 'Chưa phát được âm thanh. Hãy kiểm tra giọng đọc và thử lại.';
      }
    } finally {
      if (revision == _revision && ref.mounted) state = null;
    }
    return null;
  }
}

class ListenButton extends ConsumerWidget {
  const ListenButton({required this.phrase, required this.slow, super.key});
  final Phrase phrase;
  final bool slow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(playingPhraseProvider) == phrase.id;
    return FilledButton.tonalIcon(
      onPressed: () async {
        final message = await ref
            .read(playingPhraseProvider.notifier)
            .toggle(phrase, slow);
        if (message != null && context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(message)));
        }
      },
      icon: Icon(playing ? Icons.stop_rounded : Icons.volume_up_outlined),
      label: Text(playing ? 'Dừng' : 'Nghe phát âm'),
    );
  }
}

class SpeechSpeedSwitch extends ConsumerWidget {
  const SpeechSpeedSwitch({required this.state, super.key});
  final StudyState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    title: const Text('Nghe chậm'),
    subtitle: const Text('Áp dụng từ lần nghe tiếp theo'),
    value: state.data.slowSpeech,
    onChanged: state.busy ? null : ref.read(studyProvider.notifier).setSlow,
  );
}

class PhraseScreen extends ConsumerWidget {
  const PhraseScreen({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('Cụm của bạn'),
      leading: IconButton(
        tooltip: 'Về trang chủ',
        onPressed: () => context.go('/'),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
    ),
    body: SafeArea(
      child: StudyBody(
        builder: (state) {
          final phrase = state.data.find(id);
          if (phrase == null || !phrase.saved) {
            return const MissingPhraseContent();
          }
          return PageContent(
            children: [
              const SizedBox(height: 24),
              const Text(
                'Một cụm nhỏ, một cách diễn đạt mới.',
                style: TextStyle(color: Color(0xFF66726B)),
              ),
              const SizedBox(height: 16),
              PhraseCard(phrase: phrase, state: state, showDetail: false),
              SpeechSpeedSwitch(state: state),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: state.busy
                    ? null
                    : () async {
                        await ref.read(studyProvider.notifier).selectWidget(id);
                        if (context.mounted) context.go('/widget');
                      },
                icon: const Icon(Icons.widgets_outlined),
                label: const Text('Hiển thị cụm này trên widget'),
              ),
              if (state.error != null)
                MessageCard(message: state.error!, isError: true),
            ],
          );
        },
      ),
    ),
  );
}

class WidgetScreen extends ConsumerWidget {
  const WidgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Cài đặt')),
    body: SafeArea(
      child: StudyBody(
        builder: (state) {
          final data = state.data;
          final preferred = data.find(data.preferredId ?? '');
          final phrase = preferred?.saved == true
              ? preferred
              : (data.savedPhrases.isEmpty ? null : data.savedPhrases.first);
          final supported = ref.read(widgetServiceProvider).supported;
          return PageContent(
            children: [
              SpeechSpeedSwitch(state: state),
              const Divider(height: 32),
              const Text(
                'Gặp lại điều vừa học.',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF203D32),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Đưa một cụm quen thuộc lên màn hình khóa iPhone.',
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: Color(0xFF66726B),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF284E40), Color(0xFF6C7F62)],
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.lock_outline, color: Color(0xFFDDEBC5)),
                    const SizedBox(height: 16),
                    const Text(
                      'XEM TRƯỚC NỘI DUNG',
                      style: TextStyle(
                        color: Color(0xFFDDEBC5),
                        fontSize: 10,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      phrase?.english ?? 'Cụm đầu tiên của bạn',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      phrase?.meaning ?? 'Lưu một cụm để bắt đầu',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, height: 1.4),
                    ),
                    if (phrase != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        phrase.ipa,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFDDEBC5)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Bố cục thực tế tùy kích thước widget. iOS quyết định thời điểm cập nhật.',
                style: TextStyle(
                  color: Color(0xFF66726B),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              if (!supported)
                const MessageCard(
                  message:
                      'Widget màn hình khóa của bản thử này dành cho iPhone. '
                      'Bạn vẫn có thể đọc, nghe và lưu cụm trên thiết bị này.',
                ),
              if (state.error != null)
                MessageCard(message: state.error!, isError: true),
              if (state.widgetError != null)
                MessageCard(message: state.widgetError!),
              const Text(
                'Thêm widget trên iPhone',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              const InstructionStep(
                number: '1',
                text:
                    'Nhấn giữ màn hình khóa, chọn Tùy chỉnh rồi chọn Màn hình khóa.',
              ),
              const InstructionStep(
                number: '2',
                text:
                    'Chạm vùng widget bên dưới đồng hồ và tìm Easy Languages.',
              ),
              const InstructionStep(
                number: '3',
                text:
                    'Chọn widget chữ nhật rồi nhấn Xong. Chạm cụm để mở bài trong app.',
              ),
              const SizedBox(height: 16),
              if (supported)
                OutlinedButton.icon(
                  onPressed: state.busy
                      ? null
                      : () async {
                          await ref
                              .read(studyProvider.notifier)
                              .refreshWidget();
                          if (!context.mounted) return;
                          final result = ref.read(studyProvider).asData?.value;
                          if (result?.widgetError == null &&
                              result?.error == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Đã gửi yêu cầu cập nhật. iOS sẽ làm mới widget khi có thể.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Gửi lại nội dung cho widget'),
                ),
              const SizedBox(height: 12),
              const Text(
                'Cụm đã chọn xuất hiện đầu tiên; các cụm đã lưu tiếp theo được '
                'lên lịch luân phiên mỗi 8 giờ. Widget không tự phát âm.',
                style: TextStyle(color: Color(0xFF66726B), height: 1.5),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class InstructionStep extends StatelessWidget {
  const InstructionStep({required this.number, required this.text, super.key});
  final String number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: const Color(0xFFE6EBDC),
          child: Text(
            number,
            style: const TextStyle(fontSize: 13, color: Color(0xFF284E40)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(height: 1.5))),
      ],
    ),
  );
}

class MessageCard extends StatelessWidget {
  const MessageCard({required this.message, this.isError = false, super.key});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: isError ? const Color(0xFFFCE7E2) : const Color(0xFFF0EBD9),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Semantics(
      liveRegion: true,
      child: Text(message, style: const TextStyle(height: 1.5)),
    ),
  );
}

class MissingPhraseScreen extends StatelessWidget {
  const MissingPhraseScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: SafeArea(child: MissingPhraseContent()));
}

class MissingPhraseContent extends StatelessWidget {
  const MissingPhraseContent({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bookmark_remove_outlined, size: 48),
          const SizedBox(height: 16),
          const Text(
            'Cụm này không còn trong bộ đã lưu.',
            style: TextStyle(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          const Text(
            'Widget có thể vẫn đang hiển thị nội dung cũ. '
            'Bạn có thể chọn một cụm khác trong app.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => context.go('/'),
            child: const Text('Về các cụm của bạn'),
          ),
        ],
      ),
    ),
  );
}
