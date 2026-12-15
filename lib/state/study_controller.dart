import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/study_repository.dart';
import '../domain/phrase.dart';
import '../services/widget_service.dart';
import '../services/speech_service.dart';

final repositoryProvider = Provider<StudyRepository>((ref) {
  final database = StudyDatabase.onDevice();
  ref.onDispose(database.close);
  return StudyRepository(database);
});

final widgetServiceProvider = Provider<WidgetService>(
  (ref) => IosWidgetService(),
);
final speechServiceProvider = Provider<SpeechService>(
  (ref) => DeviceSpeechService(),
);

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

  Future<void> _change(Future<void> Function(StudyRepository) operation) async {
    final current = state.asData?.value;
    if (current == null || current.busy) return;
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
    }
  }

  Future<void> setSaved(String id, bool saved) =>
      _change((repository) => repository.setSaved(id, saved));

  Future<void> selectWidget(String id) =>
      _change((repository) => repository.selectForWidget(id));

  Future<void> setSlow(bool value) =>
      _change((repository) => repository.setSlowSpeech(value));

  Future<void> refreshWidget() => _change((_) async {});
}
