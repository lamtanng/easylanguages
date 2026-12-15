import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'domain/phrase.dart';
import 'state/study_controller.dart';
import 'ui/lesson_screens.dart';
import 'ui/screens.dart';

class EasyLanguagesApp extends ConsumerStatefulWidget {
  const EasyLanguagesApp({super.key});

  @override
  ConsumerState<EasyLanguagesApp> createState() => _EasyLanguagesAppState();
}

class _EasyLanguagesAppState extends ConsumerState<EasyLanguagesApp>
    with WidgetsBindingObserver {
  late final GoRouter _router;
  StreamSubscription<Uri?>? _links;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(path: '/widget', builder: (_, _) => const WidgetScreen()),
        GoRoute(path: '/create', builder: (_, _) => const CreateLessonScreen()),
        GoRoute(path: '/library', builder: (_, _) => const LibraryScreen()),
        GoRoute(
          path: '/lesson/:id',
          builder: (_, state) =>
              LessonDetailScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/phrase/:id',
          builder: (_, state) => PhraseScreen(id: state.pathParameters['id']!),
        ),
      ],
      errorBuilder: (_, _) => const MissingPhraseScreen(),
    );
    final service = ref.read(widgetServiceProvider);
    _links = service.links.listen(_openLink, onError: (Object _) {});
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _openLink(await service.initialLink());
      } catch (_) {
        // The local library is still usable if the widget channel is unavailable.
      }
    });
  }

  void _openLink(Uri? uri) {
    if (!mounted) return;
    final id = phraseIdFromWidgetUri(uri);
    if (id != null) _router.go('/phrase/$id');
    if (uri?.scheme == 'easylanguages' && uri?.host == 'home') _router.go('/');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(ref.read(playingPhraseProvider.notifier).stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Easy Languages',
    debugShowCheckedModeBanner: false,
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF7F5F0),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF284E40),
        primary: const Color(0xFF284E40),
        secondary: const Color(0xFFB65B32),
        surface: const Color(0xFFF7F5F0),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF7F5F0),
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    ),
    routerConfig: _router,
  );
}
