import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/study_repository.dart';
import '../data/lesson_repository.dart';
import '../domain/lesson.dart';
import '../domain/phrase.dart';
import '../services/backend_client.dart';
import '../services/image_service.dart';
import '../services/lesson_generator.dart';
import '../services/onboarding_store.dart';
import '../services/widget_service.dart';
import '../services/server_speech.dart';
import '../services/speech_service.dart';
import '../services/voice_recorder.dart';

final repositoryProvider = Provider<StudyRepository>((ref) {
  final database = StudyDatabase.onDevice();
  ref.onDispose(database.close);
  return StudyRepository(database);
});

final widgetServiceProvider = Provider<WidgetService>(
  (ref) => IosWidgetService(),
);

/// Set to false to speak only with the device voice, even with a backend.
const serverVoice = bool.fromEnvironment('SERVER_VOICE', defaultValue: true);

final imageSourceProvider = Provider<ImageSourceService>(
  (ref) => SystemImageSourceService(),
);
final imageStoreProvider = Provider<ImageStore>((ref) => AppImageStore());

/// Base URL of the backend (HTTPS). Empty keeps the built-in sample
/// generator, so a build without a backend still runs. Set it in
/// dart_defines.json; it is a public address, not a secret.
const backendUrl = String.fromEnvironment('BACKEND_URL');

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());
final lessonGeneratorProvider = Provider<LessonGenerator>((ref) {
  if (backendUrl.isEmpty) return MockLessonGenerator();
  final client = http.Client();
  ref.onDispose(client.close);
  return RemoteLessonGenerator(
    baseUrl: backendUrl,
    tokens: ref.watch(tokenStoreProvider),
    client: client,
  );
});

/// Whether the welcome pages were already seen on this install.
final onboardingStoreProvider = Provider<OnboardingStore>(
  (ref) => FileOnboardingStore(),
);

/// Records the learner's voice for the speak button.
final voiceRecorderProvider = Provider<VoiceRecorder>((ref) {
  final recorder = DeviceVoiceRecorder();
  ref.onDispose(recorder.dispose);
  return recorder;
});

/// With a backend, phrases are read in the server's Kokoro voice, and in the
/// device voice when the server has no audio for them (or is off, or offline).
final speechServiceProvider = Provider<SpeechService>((ref) {
  final device = DeviceSpeechService();
  final generator = ref.watch(lessonGeneratorProvider);
  if (generator case final AudioFetcher fetcher when serverVoice) {
    final player = AudioPlayersWavPlayer();
    ref.onDispose(player.dispose);
    return ServerSpeechService(
      fetcher: fetcher,
      player: player,
      fallback: device,
    );
  }
  return device;
});

class StudyState {
  const StudyState(
    this.data, {
    this.busy = false,
    this.error,
    this.widgetError,
  });
  final StudyData data;
  final bool busy;
  final String? error;
  final String? widgetError;
}

final studyProvider = AsyncNotifierProvider<StudyController, StudyState>(
  StudyController.new,
);

class StudyController extends AsyncNotifier<StudyState> {
  @override
  Future<StudyState> build() async {
    final data = await ref.watch(repositoryProvider).load();
    return StudyState(data, widgetError: await _publish(data));
  }

  Future<String?> _publish(StudyData data) async {
    try {
      await ref.read(widgetServiceProvider).publish(data);
      return null;
    } catch (_) {
      return 'Bài đã lưu trên máy, nhưng widget chưa cập nhật được. '
          'Bạn có thể thử lại trong mục Widget.';
    }
  }

  /// Runs one write, reloads and republishes. Returns true only when the
  /// local write succeeded; widget problems are reported separately.
  Future<bool> _change(Future<void> Function(StudyRepository) operation) async {
    final current = state.asData?.value;
    if (current == null || current.busy) return false;
    state = AsyncData(
      StudyState(current.data, busy: true, widgetError: current.widgetError),
    );
    try {
      final repository = ref.read(repositoryProvider);
      await operation(repository);
      final data = await repository.load();
      final widgetError = await _publish(data);
      if (ref.mounted) {
        state = AsyncData(StudyState(data, widgetError: widgetError));
      }
      return true;
    } catch (_) {
      if (ref.mounted) {
        state = AsyncData(
          StudyState(
            current.data,
            error: 'Chưa lưu được thay đổi. Hãy thử lại.',
            widgetError: current.widgetError,
          ),
        );
      }
      return false;
    }
  }

  /// Saves a lesson (its photo must already be in app storage). Idempotent
  /// for one request id. Returns true only after the data is really stored.
  Future<bool> saveLesson(Lesson lesson) =>
      _change((repository) => repository.saveLesson(lesson));

  Future<bool> deleteLesson(String lessonId) async {
    String? image;
    final ok = await _change((repository) async {
      image = await repository.deleteLesson(lessonId);
    });
    final path = image;
    if (ok && path != null) {
      try {
        await ref.read(imageStoreProvider).delete(path);
      } catch (_) {
        // An orphaned photo is harmless; the lesson itself is gone.
      }
    }
    return ok;
  }

  Future<void> setSaved(String id, bool saved) =>
      _change((repository) => repository.setSaved(id, saved));

  Future<void> selectWidget(String id) =>
      _change((repository) => repository.selectForWidget(id));

  Future<void> setSlow(bool value) =>
      _change((repository) => repository.setSlowSpeech(value));

  Future<void> refreshWidget() => _change((_) async {});
}
