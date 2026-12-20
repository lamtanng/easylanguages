import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../state/lesson_controller.dart';
import '../state/study_controller.dart';

const _ink = Color(0xFF1F3A2F);
const _muted = Color(0xFF4F5B54);
const _green = Color(0xFF244A3C);
const _tint = Color(0xFFEAF0EB);
const _bg = Color(0xFFF6F8F5);

/// Two pages for someone who has just installed the app: what it does, then the
/// three steps. Nothing is asked here; the camera permission comes when the
/// camera is opened. "Bỏ qua" is always there.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish({required bool capture}) async {
    try {
      await ref.read(onboardingStoreProvider).markSeen();
    } catch (_) {
      // Seeing the welcome again is better than being stuck on it.
    }
    if (!mounted) return;
    context.go('/');
    if (capture) {
      ref.read(createLessonProvider.notifier).reset();
      context.push('/create');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _bg,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _finish(capture: false),
                    child: const Text('Bỏ qua', style: TextStyle(fontSize: 17)),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: const [_WelcomePage(), _StepsPage()],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 2; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? _green : const Color(0xFFC9D3CC),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: _page == 0
                      ? FilledButton(
                          key: const Key('onboarding-next'),
                          onPressed: () => _pages.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                          ),
                          style: _big,
                          child: const Text('Tiếp tục'),
                        )
                      : FilledButton.icon(
                          key: const Key('onboarding-capture'),
                          onPressed: () => _finish(capture: true),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('Chụp ảnh đầu tiên'),
                          style: _big,
                        ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 84),
                child: _page == 1
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'App sẽ hỏi quyền dùng camera khi bạn bấm.',
                            style: TextStyle(color: _muted, fontSize: 14),
                          ),
                          TextButton(
                            onPressed: () async {
                              await _finish(capture: false);
                              if (context.mounted) context.push('/sample');
                            },
                            child: const Text('Xem bài mẫu trước'),
                          ),
                        ],
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  static final _big = FilledButton.styleFrom(
    backgroundColor: _green,
    foregroundColor: Colors.white,
    fixedSize: const Size.fromHeight(56),
    textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
  );
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The picture gives way on a short screen, the words do not.
            DemoPhoto(height: (box.maxHeight * 0.42).clamp(140.0, 300.0)),
            const SizedBox(height: 28),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chụp một món đồ.\nHọc tiếng Anh về nó.',
                    style: TextStyle(
                      fontSize: 32,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'App tìm đồ vật trong ảnh của bạn và dạy bạn cách nói chúng.',
                    style: TextStyle(fontSize: 17, height: 1.45, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StepsPage extends StatelessWidget {
  const _StepsPage();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Chỉ ba bước',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        SizedBox(height: 28),
        _Step(
          icon: Icons.photo_camera_outlined,
          title: 'Chụp',
          text: 'Chụp một góc quen thuộc trong nhà.',
        ),
        SizedBox(height: 24),
        _Step(
          icon: Icons.touch_app_outlined,
          title: 'Chạm',
          text: 'Chạm một từ trên ảnh để nghe và xem nghĩa.',
        ),
        SizedBox(height: 24),
        _Step(
          icon: Icons.mic_none_rounded,
          title: 'Nói',
          text: 'Nói theo, rồi nghe lại giọng của bạn.',
        ),
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(color: _tint, shape: BoxShape.circle),
        child: Icon(icon, color: _green, size: 26),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            Text(
              text,
              style: const TextStyle(fontSize: 17, height: 1.4, color: _muted),
            ),
          ],
        ),
      ),
    ],
  );
}

/// A small drawn "photo" with names on it, for the welcome page and an empty
/// home: it shows what the app does without needing a picture file.
class DemoPhoto extends StatelessWidget {
  const DemoPhoto({required this.height, super.key});
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final h = box.maxHeight;
            Widget shape(
              double l,
              double t,
              double sw,
              double sh,
              Color c, {
              double r = 6,
            }) => Positioned(
              left: l * w,
              top: t * h,
              width: sw * w,
              height: sh * h,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(r),
                ),
              ),
            );
            return Stack(
              children: [
                const Positioned.fill(
                  child: ColoredBox(color: Color(0xFF4A4338)),
                ),
                shape(0, 0, 1, 0.42, const Color(0xFF3B5A45), r: 0),
                shape(0.08, 0.12, 0.28, 0.3, const Color(0xFF2F5A3A), r: 80),
                shape(0.34, 0.2, 0.3, 0.3, const Color(0xFF1D1F1E), r: 28),
                shape(0.1, 0.55, 0.16, 0.2, const Color(0xFFA9A493)),
                shape(0.42, 0.55, 0.26, 0.14, const Color(0xFF3B4148)),
                shape(0.6, 0.72, 0.14, 0.1, const Color(0xFF8A5A3A)),
                _Tag('laptop', 0.5 * w, 0.52 * h),
                _Tag('stool', 0.18 * w, 0.5 * h),
                _Tag('book', 0.56 * w, 0.74 * h),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.word, this.x, this.y);
  final String word;
  final double x;
  final double y;

  @override
  Widget build(BuildContext context) => Positioned(
    left: x,
    top: y,
    child: Row(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: _green, width: 3),
          ),
        ),
        const SizedBox(width: 4),
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _green,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Text(
            word,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
