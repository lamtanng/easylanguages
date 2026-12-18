import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/services/backend_client.dart';
import 'package:easy_languages/services/lesson_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

/// The backend's own sample answer, shared with the server's tests so the
/// two sides cannot drift apart.
Map<String, Object?> serverFixture() =>
    (jsonDecode(
              File(
                'server/test/fixtures/lesson_response.json',
              ).readAsStringSync(),
            )
            as Map)
        .cast<String, Object?>();

http.Response jsonResponse(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

const quotaJson = {
  'limit': 3,
  'used': 1,
  'remaining': 2,
  'resetsAt': '2026-12-15T17:00:00.000Z',
  'timezone': 'Asia/Ho_Chi_Minh',
};

void main() {
  late Directory temp;
  late String photo;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('backend_client_test');
    photo = '${temp.path}/photo.jpg';
    File(photo).writeAsBytesSync([0xff, 0xd8, 0xff, 0xd9]);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  RemoteLessonGenerator generatorFor(
    Future<http.Response> Function(http.Request request) handler, {
    TokenStore? tokens,
    Duration timeout = const Duration(seconds: 5),
  }) => RemoteLessonGenerator(
    baseUrl: 'https://api.example.test/',
    tokens: tokens ?? MemoryTokenStore('saved.token'),
    client: MockClient(handler),
    timeout: timeout,
    retryPause: Duration.zero,
    clock: () => DateTime.utc(2026, 12, 15, 10),
  );

  test(
    'the server fixture becomes a valid lesson with focus phrases chosen',
    () {
      final lesson = lessonFromServerJson(
        (serverFixture()['lesson'] as Map).cast<String, Object?>(),
        requestId: 'req-1',
        imagePath: 'photo.jpg',
        createdAt: DateTime.utc(2026),
      );
      expect(lessonProblems(lesson), isEmpty);
      expect(lesson.id, 'lesson-req-1');
      expect(lesson.objects.map((o) => o.id), ['desk', 'laptop', 'cup']);
      expect(lesson.selectedPhrases.map((p) => p.id), [
        'at-my-desk',
        'use-my-laptop',
        'a-cup-of-tea',
      ]);
      expect(
        lesson.objects.first.box.width,
        closeTo(0.16, 1e-9),
      ); // square around the server point
      expect(lesson.paragraph.sentences, hasLength(3));
    },
  );

  test('uploads the photo with the token and returns the lesson', () async {
    late http.Request seen;
    final generator = generatorFor((request) async {
      seen = request;
      return jsonResponse(200, {
        'requestId': 'req-0001',
        'lesson': serverFixture()['lesson'],
        'quota': quotaJson,
      });
    });
    final lesson = await generator.generate(
      requestId: 'req-0001',
      imagePath: photo,
    );
    expect(seen.method, 'POST');
    expect(seen.url.toString(), 'https://api.example.test/v1/lessons');
    expect(seen.headers['authorization'], 'Bearer saved.token');
    expect(seen.headers['content-type'], startsWith('multipart/form-data'));
    final body = latin1.decode(seen.bodyBytes);
    expect(body, contains('name="requestId"'));
    expect(body, contains('req-0001'));
    expect(body, contains('name="image"'));
    expect(lesson.requestId, 'req-0001');
    expect(lesson.imagePath, photo);
    expect(lessonProblems(lesson), isEmpty);
  });

  test('registers once when there is no token and then reuses it', () async {
    final tokens = MemoryTokenStore();
    var installs = 0;
    final generator = generatorFor((request) async {
      if (request.url.path == '/v1/installs') {
        installs++;
        return jsonResponse(201, {
          'installId': 'abc',
          'token': 'abc.secret',
          'quota': quotaJson,
        });
      }
      expect(request.headers['authorization'], 'Bearer abc.secret');
      return jsonResponse(200, {
        'lesson': serverFixture()['lesson'],
        'quota': quotaJson,
      });
    }, tokens: tokens);
    await generator.generate(requestId: 'req-0001', imagePath: photo);
    await generator.generate(requestId: 'req-0002', imagePath: photo);
    expect(installs, 1);
    expect(tokens.token, 'abc.secret');
  });

  test(
    'a rejected token is replaced once and the request is retried',
    () async {
      final tokens = MemoryTokenStore('old.token');
      var lessonCalls = 0;
      final generator = generatorFor((request) async {
        if (request.url.path == '/v1/installs') {
          return jsonResponse(201, {'token': 'new.token'});
        }
        lessonCalls++;
        if (request.headers['authorization'] == 'Bearer old.token') {
          return jsonResponse(401, {
            'error': {'code': 'unauthorized', 'message': 'no'},
          });
        }
        return jsonResponse(200, {'lesson': serverFixture()['lesson']});
      }, tokens: tokens);
      await generator.generate(requestId: 'req-0001', imagePath: photo);
      expect(lessonCalls, 2);
      expect(tokens.token, 'new.token');
    },
  );

  test('gives up when the server keeps rejecting the token', () async {
    final generator = generatorFor((request) async {
      if (request.url.path == '/v1/installs') {
        return jsonResponse(201, {'token': 'x.y'});
      }
      return jsonResponse(401, {
        'error': {'code': 'unauthorized', 'message': 'no'},
      });
    });
    expect(
      generator.generate(requestId: 'req-0001', imagePath: photo),
      throwsA(
        isA<LessonGenerationException>().having(
          (e) => e.code,
          'code',
          'unauthorized',
        ),
      ),
    );
  });

  group('error messages', () {
    Future<LessonGenerationException> failWith(
      int status,
      String code, {
      Map<String, Object?> extra = const {},
    }) async {
      final generator = generatorFor(
        (_) async => jsonResponse(status, {
          'error': {'code': code, 'message': 'x', ...extra},
        }),
      );
      try {
        await generator.generate(requestId: 'req-0001', imagePath: photo);
      } on LessonGenerationException catch (error) {
        return error;
      }
      fail('expected a LessonGenerationException');
    }

    test(
      'quota_exceeded says when the allowance renews and is not retryable',
      () async {
        final error = await failWith(
          429,
          'quota_exceeded',
          extra: {
            'quota': {...quotaJson, 'used': 3, 'remaining': 0},
          },
        );
        expect(error.retryable, isFalse);
        expect(error.quota!.remaining, 0);
        expect(error.message, contains('hết lượt'));
        final resets = error.quota!.resetsAt!;
        expect(
          error.message,
          contains(
            '${resets.hour.toString().padLeft(2, '0')}:'
            '${resets.minute.toString().padLeft(2, '0')}',
          ),
        );
      },
    );

    test('a photo the server cannot use asks for another photo', () async {
      for (final code in ['no_objects', 'invalid_image', 'service_busy']) {
        final error = await failWith(code == 'service_busy' ? 503 : 422, code);
        expect(error.retryable, isFalse, reason: code);
        expect(error.message, isNotEmpty);
      }
    });

    test('temporary problems can be retried with the same photo', () async {
      for (final code in [
        'provider_error',
        'timeout',
        'invalid_content',
        'rate_limited',
        'in_progress',
        'something_new',
      ]) {
        final error = await failWith(500, code);
        expect(error.retryable, isTrue, reason: code);
        expect(error.code, code);
      }
    });

    test('an HTML or empty error page is still handled', () async {
      final generator = generatorFor(
        (_) async => http.Response('<html>Bad gateway</html>', 502),
      );
      await expectLater(
        generator.generate(requestId: 'req-0001', imagePath: photo),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.retryable,
            'retryable',
            isTrue,
          ),
        ),
      );
    });
  });

  group('a flaky connection', () {
    const ngrokPage =
        '<!DOCTYPE html><html><body>ERR_NGROK_3200 The endpoint is offline</body></html>';
    http.Response htmlError(int status) => http.Response(
      ngrokPage,
      status,
      headers: {'content-type': 'text/html'},
    );
    http.Response lessonOk() => jsonResponse(200, {
      'lesson': serverFixture()['lesson'],
      'quota': quotaJson,
    });

    test(
      'an HTML error page from the tunnel is explained, not called a failure to create',
      () async {
        final generator = generatorFor((_) async => htmlError(404));
        await expectLater(
          generator.generate(requestId: 'req-0001', imagePath: photo),
          throwsA(
            isA<LessonGenerationException>()
                .having((e) => e.code, 'code', 'gateway')
                .having((e) => e.retryable, 'retryable', isTrue)
                .having(
                  (e) => e.message,
                  'message',
                  contains('tạm thời không phản hồi'),
                ),
          ),
        );
      },
    );

    test(
      'a dropped first attempt is retried once with the same request id',
      () async {
        final bodies = <String>[];
        final generator = generatorFor((request) async {
          bodies.add(latin1.decode(request.bodyBytes));
          return bodies.length == 1 ? htmlError(503) : lessonOk();
        });
        final lesson = await generator.generate(
          requestId: 'req-0001',
          imagePath: photo,
        );
        expect(bodies, hasLength(2));
        expect(lessonProblems(lesson), isEmpty);
        // Both attempts carried the same id, so the server can replay one lesson.
        expect(bodies.every((body) => body.contains('req-0001')), isTrue);
      },
    );

    test('a connection that drops is retried once too', () async {
      var calls = 0;
      final generator = generatorFor((_) async {
        calls++;
        if (calls == 1) throw const SocketException('connection reset');
        return lessonOk();
      });
      await generator.generate(requestId: 'req-0001', imagePath: photo);
      expect(calls, 2);
    });

    test('it gives up after one retry', () async {
      var calls = 0;
      final generator = generatorFor((_) async {
        calls++;
        return htmlError(503);
      });
      await expectLater(
        generator.generate(requestId: 'req-0001', imagePath: photo),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.code,
            'code',
            'gateway',
          ),
        ),
      );
      expect(calls, 2);
    });

    test('a timeout is not retried: it already took long enough', () async {
      var calls = 0;
      final generator = generatorFor((_) {
        calls++;
        return Completer<http.Response>().future;
      }, timeout: const Duration(milliseconds: 50));
      await expectLater(
        generator.generate(requestId: 'req-0001', imagePath: photo),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.code,
            'code',
            'timeout',
          ),
        ),
      );
      expect(calls, 1);
    });

    test('a clear answer from the server is never retried', () async {
      var calls = 0;
      final generator = generatorFor((_) async {
        calls++;
        return jsonResponse(422, {
          'error': {'code': 'no_objects', 'message': 'x'},
        });
      });
      await expectLater(
        generator.generate(requestId: 'req-0001', imagePath: photo),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.code,
            'code',
            'no_objects',
          ),
        ),
      );
      expect(calls, 1);
    });

    test('regenerating a paragraph retries with one id as well', () async {
      final lesson = lessonFromServerJson(
        (serverFixture()['lesson'] as Map).cast<String, Object?>(),
        requestId: 'req-1',
        imagePath: 'photo.jpg',
        createdAt: DateTime.utc(2026),
      );
      final ids = <Object?>[];
      var calls = 0;
      final generator = generatorFor((request) async {
        calls++;
        ids.add((jsonDecode(request.body) as Map)['requestId']);
        if (calls == 1) return htmlError(502);
        return jsonResponse(200, {
          'paragraph': (serverFixture()['lesson'] as Map)['paragraph'],
        });
      });
      final fresh = await generator.regenerateParagraph(
        lesson.removeObject('laptop'),
      );
      expect(calls, 2);
      expect(ids[0], ids[1]);
      expect(fresh.stale, isFalse);
    });
  });

  test(
    'network failures and slow servers are reported, not thrown raw',
    () async {
      final offline = generatorFor(
        (_) async => throw const SocketException('no route'),
      );
      await expectLater(
        offline.generate(requestId: 'req-0001', imagePath: photo),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.code,
            'code',
            'network',
          ),
        ),
      );

      final slow = generatorFor(
        (_) => Completer<http.Response>().future,
        timeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        slow.generate(requestId: 'req-0001', imagePath: photo),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.code,
            'code',
            'timeout',
          ),
        ),
      );
    },
  );

  test('a malformed lesson from the server is rejected', () async {
    final generator = generatorFor(
      (_) async => jsonResponse(200, {
        'lesson': {'objects': 'nope'},
      }),
    );
    await expectLater(
      generator.generate(requestId: 'req-0001', imagePath: photo),
      throwsA(
        isA<LessonGenerationException>().having(
          (e) => e.code,
          'code',
          'invalid_response',
        ),
      ),
    );
  });

  group('regenerateParagraph', () {
    Lesson sample() => lessonFromServerJson(
      (serverFixture()['lesson'] as Map).cast<String, Object?>(),
      requestId: 'req-1',
      imagePath: 'photo.jpg',
      createdAt: DateTime.utc(2026),
    );

    test(
      'sends only the retained objects and returns a fresh lesson',
      () async {
        late Map<String, Object?> sent;
        final generator = generatorFor((request) async {
          sent = (jsonDecode(request.body) as Map).cast<String, Object?>();
          return jsonResponse(200, {
            'paragraph': {
              'sentences': [
                {
                  'english': 'I sit at my desk. I drink a cup of tea.',
                  'vietnamese': 'Tôi ngồi ở bàn. Tôi uống một tách trà.',
                  'ipa': '/aɪ/',
                },
              ],
            },
          });
        });
        final stale = sample().removeObject('laptop');
        expect(stale.stale, isTrue);
        final fresh = await generator.regenerateParagraph(stale);
        expect(fresh.stale, isFalse);
        expect(fresh.paragraph.sentences, hasLength(1));
        expect(sent['requestId'], matches(RegExp(r'^[a-z0-9]{16}$')));
        expect(sent['objects'], [
          {'word': 'desk', 'focusPhrase': 'at my desk'},
          {'word': 'cup', 'focusPhrase': 'a cup of tea'},
        ]);
      },
    );

    test('a paragraph that misses a focus phrase is refused', () async {
      final generator = generatorFor(
        (_) async => jsonResponse(200, {
          'paragraph': {
            'sentences': [
              {'english': 'Nothing useful.', 'vietnamese': 'x', 'ipa': '/x/'},
            ],
          },
        }),
      );
      await expectLater(
        generator.regenerateParagraph(sample().removeObject('laptop')),
        throwsA(
          isA<LessonGenerationException>().having(
            (e) => e.code,
            'code',
            'invalid_content',
          ),
        ),
      );
    });
  });

  test('quota() reads the allowance', () async {
    final generator = generatorFor((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/v1/quota');
      return jsonResponse(200, quotaJson);
    });
    final quota = (await generator.quota())!;
    expect((quota.limit, quota.used, quota.remaining), (3, 1, 2));
    expect(quota.resetsAt, DateTime.utc(2026, 12, 15, 17).toLocal());
  });
}
