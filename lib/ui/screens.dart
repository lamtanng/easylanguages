import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/phrase.dart';
import '../state/lesson_controller.dart';
import '../state/study_controller.dart';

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

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Row(
        children: [
          Icon(Icons.spa_outlined),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Easy Languages',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: const AppNavigation(index: 0),
    body: SafeArea(
      child: StudyBody(
        builder: (state) => PageContent(
          children: [
            const SizedBox(height: 16),
            Text(
              'MỘT CHÚT MỖI NGÀY',
              style: TextStyle(
                color: Theme.of(context).colorScheme.secondary,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Tiếng Anh từ\nnhững điều quen thuộc.',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                height: 1.15,
                color: Color(0xFF203D32),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Nghe một cụm, hiểu cách dùng, rồi gặp lại trên màn hình khóa.',
              style: TextStyle(
                fontSize: 16,
                height: 1.5,
                color: Color(0xFF66726B),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () {
                ref.read(createLessonProvider.notifier).reset();
                context.push('/create');
              },
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Tạo bài từ ảnh'),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF284E40),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.bookmarks_outlined,
                    color: Color(0xFFDDEBC5),
                    size: 32,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${state.data.savedPhrases.length} cụm trong bộ đã lưu',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Một khoảng nhỏ cho việc học mỗi ngày.',
                          style: TextStyle(
                            color: Color(0xFFD3E0D6),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Góc làm việc',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  label: const Text('Bài mẫu'),
                  side: BorderSide.none,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                ),
              ],
            ),
            const SizedBox(height: 4),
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
            const SizedBox(height: 12),
            SpeechSpeedSwitch(state: state),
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
    appBar: AppBar(title: const Text('Một cụm ngoài màn hình')),
    bottomNavigationBar: const AppNavigation(index: 2),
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
              const SizedBox(height: 16),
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

class AppNavigation extends StatelessWidget {
  const AppNavigation({required this.index, super.key});
  final int index;

  @override
  Widget build(BuildContext context) => NavigationBar(
    selectedIndex: index,
    onDestinationSelected: (value) =>
        context.go(const ['/', '/library', '/widget'][value]),
    destinations: const [
      NavigationDestination(
        icon: Icon(Icons.auto_stories_outlined),
        selectedIcon: Icon(Icons.auto_stories),
        label: 'Cụm của bạn',
      ),
      NavigationDestination(
        icon: Icon(Icons.photo_library_outlined),
        selectedIcon: Icon(Icons.photo_library),
        label: 'Bài học',
      ),
      NavigationDestination(
        icon: Icon(Icons.widgets_outlined),
        selectedIcon: Icon(Icons.widgets),
        label: 'Widget',
      ),
    ],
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
