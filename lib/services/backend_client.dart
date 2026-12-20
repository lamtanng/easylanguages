import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/lesson.dart';
import 'lesson_generator.dart';
import 'speech_service.dart';

/// Where the per-install token is kept. On iOS this is the Keychain, which
/// also survives deleting and reinstalling the app.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'backend_token';

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Creates lessons through the Easy Languages backend, which holds the model
/// router's key. The app only ever holds its own revocable install token.
class RemoteLessonGenerator implements LessonGenerator, AudioFetcher {
  RemoteLessonGenerator({
    required String baseUrl,
    required this.tokens,
    http.Client? client,
    this.timeout = const Duration(seconds: 75),
    this.retryPause = const Duration(seconds: 2),
    DateTime Function()? clock,
  }) : baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final String baseUrl;
  final TokenStore tokens;
  final Duration timeout;

  /// How long to wait before the one automatic retry of a transient failure.
  final Duration retryPause;
  final http.Client _client;
  final DateTime Function() _clock;

  @override
  Future<Lesson> generate({
    required String requestId,
    required String imagePath,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final extension = imagePath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final body = await _call(
      (token) => http.MultipartRequest('POST', _uri('/v1/lessons'))
        ..headers['authorization'] = 'Bearer $token'
        ..fields['requestId'] = requestId
        ..files.add(
          http.MultipartFile.fromBytes(
            'image',
            bytes,
            filename: 'photo.$extension',
          ),
        ),
    );
    try {
      return lessonFromServerJson(
        (body['lesson'] as Map).cast<String, Object?>(),
        requestId: requestId,
        imagePath: imagePath,
        createdAt: _clock(),
      );
    } on Object {
      throw _invalidResponse;
    }
  }

  @override
  Future<Lesson> regenerateParagraph(Lesson lesson) async {
    // One id for both attempts, so a retry never creates a second paragraph.
    final requestId = _newId();
    final objects = [
      for (final object in lesson.retainedObjects)
        for (final phrase in object.phrases.where((p) => p.focus).take(1))
          {'word': object.word, 'focusPhrase': phrase.english},
    ];
    final body = await _call(
      (token) => http.Request('POST', _uri('/v1/lessons/paragraph'))
        ..headers['authorization'] = 'Bearer $token'
        ..headers['content-type'] = 'application/json'
        ..body = jsonEncode({'requestId': requestId, 'objects': objects}),
    );
    try {
      final sentences = (((body['paragraph'] as Map)['sentences']) as List)
          .map((e) => Sentence.fromJson((e as Map).cast<String, Object?>()))
          .toList();
      final rebuilt = lesson.copyWith(
        paragraph: LessonParagraph(sentences),
        stale: false,
      );
      validateLesson(rebuilt);
      return rebuilt;
    } on InvalidLessonException {
      throw _errorFor('invalid_content');
    } on Object {
      throw _invalidResponse;
    }
  }

  @override
  Future<GeneratorQuota?> quota() async {
    final response = await _authorized(
      (token) =>
          http.Request('GET', _uri('/v1/quota'))
            ..headers['authorization'] = 'Bearer $token',
    );
    final body = _decode(response);
    try {
      return _quotaFrom(body);
    } on Object {
      throw _invalidResponse;
    }
  }

  /// The server's Kokoro recording of [text], or null when it has none yet
  /// (404), speech is off on the server, or anything went wrong: the app then
  /// uses the device voice, so this never throws.
  @override
  Future<Uint8List?> fetchAudio(String text, {required bool slow}) async {
    try {
      final uri = Uri.parse('$baseUrl/v1/audio').replace(
        queryParameters: {'text': text, 'speed': slow ? 'slow' : 'normal'},
      );
      final response = await _authorized(
        (token) =>
            http.Request('GET', uri)
              ..headers['authorization'] = 'Bearer $token',
      );
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
      return response.bodyBytes;
    } on Object {
      return null;
    }
  }

  // ---------------------------------------------------------------- plumbing

  /// Sends a request and reads its answer. A failure that is probably only
  /// the connection (no JSON answer, or the connection dropped) is tried once
  /// more after a short pause. Both attempts use the same request id, so the
  /// server replays a finished lesson instead of making another. A timeout is
  /// not retried: it already took long enough.
  Future<Map<String, Object?>> _call(
    http.BaseRequest Function(String token) build,
  ) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return _decode(await _authorized(build));
      } on LessonGenerationException catch (error) {
        final transient = error.code == 'gateway' || error.code == 'network';
        if (!transient || attempt >= 1) rethrow;
        await Future<void>.delayed(retryPause);
      }
    }
  }

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  /// Sends a request with the install token, registering first when there is
  /// none, and once more with a fresh token if the server rejects the old one.
  Future<http.Response> _authorized(
    http.BaseRequest Function(String token) build,
  ) async {
    var response = await _send(build(await _token()));
    if (response.statusCode == 401) {
      await tokens.clear();
      response = await _send(build(await _token()));
    }
    return response;
  }

  Future<http.Response> _send(http.BaseRequest request) async {
    try {
      final streamed = await _client.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw _errorFor('timeout');
    } on Object {
      throw _errorFor('network');
    }
  }

  Future<String> _token() async {
    final saved = await tokens.read();
    if (saved != null && saved.isNotEmpty) return saved;
    final response = await _send(http.Request('POST', _uri('/v1/installs')));
    final body = _decode(response);
    final token = body['token'];
    if (token is! String || token.isEmpty) throw _invalidResponse;
    await tokens.write(token);
    return token;
  }

  Map<String, Object?> _decode(http.Response response) {
    Map<String, Object?>? body;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) body = decoded.cast<String, Object?>();
    } on Object {
      // Handled below as an unusable answer.
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (body == null) throw _invalidResponse;
      return body;
    }
    final error = body?['error'];
    // Our server always answers JSON. Anything else (an HTML error page from
    // the tunnel or a proxy) means the request never reached it.
    final code = body == null
        ? 'gateway'
        : error is Map && error['code'] is String
        ? error['code'] as String
        : 'unknown';
    GeneratorQuota? quota;
    if (error is Map && error['quota'] is Map) {
      try {
        quota = _quotaFrom((error['quota'] as Map).cast<String, Object?>());
      } on Object {
        quota = null;
      }
    }
    throw _errorFor(code, quota: quota);
  }

  GeneratorQuota _quotaFrom(Map<String, Object?> json) {
    final resets = json['resetsAt'];
    return GeneratorQuota(
      limit: (json['limit'] as num).toInt(),
      used: (json['used'] as num).toInt(),
      remaining: (json['remaining'] as num).toInt(),
      resetsAt: resets is String ? DateTime.tryParse(resets)?.toLocal() : null,
    );
  }

  LessonGenerationException get _invalidResponse =>
      _errorFor('invalid_response');

  LessonGenerationException _errorFor(String code, {GeneratorQuota? quota}) {
    switch (code) {
      case 'quota_exceeded':
        final resets = quota?.resetsAt;
        final when = resets == null
            ? ''
            : ' Lượt mới có từ ${_two(resets.hour)}:${_two(resets.minute)}.';
        return LessonGenerationException(
          code,
          'Bạn đã dùng hết lượt tạo bài hôm nay.$when',
          retryable: false,
          quota: quota,
        );
      case 'service_busy':
        return LessonGenerationException(
          code,
          'Dịch vụ đã đạt giới hạn trong ngày. Hãy quay lại vào ngày mai.',
          retryable: false,
          quota: quota,
        );
      case 'no_objects':
        return LessonGenerationException(
          code,
          'Không thấy đồ vật rõ ràng trong ảnh. Hãy chụp gần hơn, đủ sáng, '
          'hoặc chọn ảnh khác.',
          retryable: false,
        );
      case 'invalid_image':
        return LessonGenerationException(
          code,
          'Ảnh này không dùng được. Hãy chọn một ảnh JPEG hoặc PNG khác.',
          retryable: false,
        );
      case 'rate_limited':
        return LessonGenerationException(
          code,
          'Bạn thao tác hơi nhanh. Hãy đợi một chút rồi thử lại.',
        );
      case 'in_progress':
        return LessonGenerationException(
          code,
          'Bài này vẫn đang được tạo. Hãy đợi vài giây rồi thử lại.',
        );
      case 'invalid_content':
        return LessonGenerationException(
          code,
          'Nội dung tạo ra chưa hợp lệ nên chưa được hiển thị. '
          'Hãy thử lại hoặc chọn ảnh khác.',
        );
      case 'provider_error':
        return LessonGenerationException(
          code,
          'Dịch vụ AI đang bận hoặc gặp lỗi. Hãy thử lại sau ít phút.',
        );
      case 'timeout':
        return LessonGenerationException(
          code,
          'Việc tạo bài mất quá lâu. Ảnh vẫn được giữ, bạn có thể thử lại.',
        );
      case 'network':
        return LessonGenerationException(
          code,
          'Không kết nối được tới máy chủ. Hãy kiểm tra mạng rồi thử lại.',
        );
      case 'gateway':
        return LessonGenerationException(
          code,
          'Máy chủ tạm thời không phản hồi, có thể do đường truyền hoặc '
          'đường hầm đang gián đoạn. Hãy thử lại sau ít giây; ảnh vẫn được giữ.',
        );
      case 'unauthorized':
        return LessonGenerationException(
          code,
          'Chưa xác thực được với máy chủ. Hãy thử lại.',
        );
      default:
        return LessonGenerationException(
          code,
          'Chưa tạo được bài học. Hãy thử lại sau.',
        );
    }
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static final _random = Random.secure();
  static String _newId() =>
      List.generate(16, (_) => _random.nextInt(36).toRadixString(36)).join();
}

/// Builds a [Lesson] from the backend's lesson JSON (the contract in
/// `server/README.md`). Phrases the server marked as focus start selected.
Lesson lessonFromServerJson(
  Map<String, Object?> json, {
  required String requestId,
  required String imagePath,
  required DateTime createdAt,
}) {
  double number(Object? value) => (value as num).toDouble();
  final objects = (json['objects'] as List).map((raw) {
    final o = (raw as Map).cast<String, Object?>();
    final box = (o['box'] as Map).cast<String, Object?>();
    // Older servers send only a box; then the label points at its centre.
    final rawPoint = o['point'];
    final point = rawPoint is Map
        ? NormPoint(number(rawPoint['x']), number(rawPoint['y']))
        : null;
    return LessonObject(
      id: o['id'] as String,
      word: o['word'] as String,
      wordMeaning: o['wordMeaning'] as String,
      wordIpa: o['wordIpa'] as String,
      box: NormBox(
        number(box['left']),
        number(box['top']),
        number(box['width']),
        number(box['height']),
      ),
      point: point,
      phrases: (o['phrases'] as List).map((rawPhrase) {
        final p = (rawPhrase as Map).cast<String, Object?>();
        final focus = p['focus'] as bool;
        return LessonPhrase(
          id: p['id'] as String,
          english: p['english'] as String,
          meaning: p['meaning'] as String,
          ipa: p['ipa'] as String,
          focus: focus,
          selected: focus,
        );
      }).toList(),
    );
  }).toList();
  final sentences = ((json['paragraph'] as Map)['sentences'] as List)
      .map((e) => Sentence.fromJson((e as Map).cast<String, Object?>()))
      .toList();
  return Lesson(
    id: 'lesson-$requestId',
    requestId: requestId,
    imagePath: imagePath,
    createdAt: createdAt,
    objects: objects,
    paragraph: LessonParagraph(sentences),
  );
}
