import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:easy_languages/services/backend_client.dart';
import 'package:easy_languages/services/server_speech.dart';
import 'package:easy_languages/services/speech_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Tokens implements TokenStore {
  _Tokens([this.token]);
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

class _Fetcher implements AudioFetcher {
  final calls = <String>[];
  Uint8List? answer = Uint8List.fromList([1, 2, 3]);

  /// When set, only these texts have audio (the rest answer null).
  Map<String, Uint8List>? byText;
  Completer<Uint8List?>? gate;

  /// Texts whose answer the test releases by hand.
  Map<String, Completer<Uint8List?>>? pending;
  Object? error;

  @override
  Future<Uint8List?> fetchAudio(String text, {required bool slow}) async {
    calls.add('${slow ? 'slow' : 'normal'}:$text');
    if (error != null) throw error!;
    if (gate != null) return gate!.future;
    final held = pending?[text];
    if (held != null) return held.future;
    if (byText != null) return byText![text];
    return answer;
  }
}

class _Player implements WavPlayer {
  final played = <Uint8List>[];
  int stops = 0;
  Completer<void>? playing;

  /// When true, play() stays open until stop() (like real playback).
  bool hold = false;

  @override
  Future<void> play(Uint8List wav) async {
    played.add(wav);
    if (!hold) return;
    playing = Completer<void>();
    await playing!.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    if (playing != null && !playing!.isCompleted) playing!.complete();
  }
}

class _Device implements SpeechService {
  @override
  final ValueListenable<bool> waiting = ValueNotifier(false);
  @override
  Future<void> prefetch(List<String> texts, {required bool slow}) async {}

  final spoken = <String>[];
  int stops = 0;
  @override
  Future<void> speak(String text, {required bool slow}) async =>
      spoken.add('${slow ? 'slow' : 'normal'}:$text');
  @override
  Future<void> stop() async => stops++;
}

void main() {
  group('ServerSpeechService', () {
    late _Fetcher fetcher;
    late _Player player;
    late _Device device;
    late ServerSpeechService service;

    setUp(() {
      fetcher = _Fetcher();
      player = _Player();
      device = _Device();
      service = ServerSpeechService(
        fetcher: fetcher,
        player: player,
        fallback: device,
        fetchTimeout: const Duration(milliseconds: 50),
        cacheSize: 2,
      );
    });

    test('plays the server audio and not the device voice', () async {
      await service.speak('at my desk', slow: false);
      expect(fetcher.calls, ['normal:at my desk']);
      expect(player.played, hasLength(1));
      expect(device.spoken, isEmpty);
    });

    test('speaks a paragraph one sentence at a time, in order', () async {
      fetcher.byText = {
        'I sit at my desk.': Uint8List.fromList([1]),
        'I use my laptop.': Uint8List.fromList([2]),
        'I drink tea!': Uint8List.fromList([3]),
      };
      await service.speak(
        'I sit at my desk. I use my laptop. I drink tea!',
        slow: false,
      );
      expect(fetcher.calls, [
        'normal:I sit at my desk.',
        'normal:I use my laptop.',
        'normal:I drink tea!',
      ]);
      expect(player.played.map((wav) => wav.single), [1, 2, 3]);
      expect(device.spoken, isEmpty);
    });

    test(
      'plays the sentences it has, then reads from the first missing one in the device voice',
      () async {
        fetcher.byText = {
          'One.': Uint8List.fromList([1]),
        };
        await service.speak('One. Two. Three.', slow: true);
        expect(player.played.map((wav) => wav.single), [1]);
        expect(device.spoken, ['slow:Two. Three.']);
      },
    );

    test(
      'with no recording at all the whole text is read by the device',
      () async {
        fetcher.answer = null;
        await service.speak('One. Two.', slow: false);
        expect(player.played, isEmpty);
        expect(device.spoken, ['normal:One. Two.']);
      },
    );

    test(
      'the first sentence plays while the others are still loading',
      () async {
        final second = Completer<Uint8List?>();
        fetcher.pending = {'Two.': second};
        fetcher.byText = {
          'One.': Uint8List.fromList([1]),
        };
        final done = service.speak('One. Two.', slow: false);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(player.played.map((wav) => wav.single), [1]);
        // Waiting again for the second one, with the button showing it.
        expect(service.waiting.value, isTrue);
        second.complete(Uint8List.fromList([2]));
        await done;
        expect(player.played.map((wav) => wav.single), [1, 2]);
        expect(service.waiting.value, isFalse);
      },
    );

    test('prefetched phrases play without another download', () async {
      await service.prefetch([
        'I sit at my desk.',
        'I use my laptop.',
      ], slow: false);
      expect(fetcher.calls.length, 2);
      await service.speak('I sit at my desk.', slow: false);
      expect(fetcher.calls.length, 2);
      expect(player.played, hasLength(1));
    });

    test('a tap during a prefetch shares its download', () async {
      final gate = Completer<Uint8List?>();
      fetcher.pending = {'One.': gate};
      final prefetching = service.prefetch(['One.'], slow: false);
      final speaking = service.speak('One.', slow: false);
      await Future<void>.delayed(Duration.zero);
      gate.complete(Uint8List.fromList([9]));
      await Future.wait([prefetching, speaking]);
      expect(fetcher.calls, ['normal:One.']);
      expect(player.played.single.single, 9);
    });

    test('stops between sentences of a paragraph', () async {
      fetcher.byText = {
        'One.': Uint8List.fromList([1]),
        'Two.': Uint8List.fromList([2]),
      };
      player.hold = true;
      final speaking = service.speak('One. Two.', slow: false);
      await Future<void>.delayed(Duration.zero);
      await service.stop();
      await speaking;
      expect(player.played, hasLength(1));
    });

    test('asks for the slow recording when slow', () async {
      await service.speak('at my desk', slow: true);
      expect(fetcher.calls, ['slow:at my desk']);
    });

    test('uses the device voice when the server has no audio', () async {
      fetcher.answer = null;
      await service.speak('at my desk', slow: true);
      expect(player.played, isEmpty);
      expect(device.spoken, ['slow:at my desk']);
    });

    test('uses the device voice when the lookup fails or is empty', () async {
      fetcher.error = StateError('offline');
      await service.speak('a', slow: false);
      fetcher.error = null;
      fetcher.answer = Uint8List(0);
      await service.speak('b', slow: false);
      expect(device.spoken, ['normal:a', 'normal:b']);
      expect(player.played, isEmpty);
    });

    test('gives up waiting for a slow server', () async {
      fetcher.gate = Completer<Uint8List?>();
      await service.speak('at my desk', slow: false);
      expect(device.spoken, ['normal:at my desk']);
    });

    test('does not download the same audio twice', () async {
      await service.speak('at my desk', slow: false);
      await service.speak('at my desk', slow: false);
      expect(fetcher.calls, hasLength(1));
      expect(player.played, hasLength(2));
    });

    test('keeps only the most recent recordings', () async {
      for (final text in ['a', 'b', 'c']) {
        await service.speak(text, slow: false);
      }
      await service.speak('a', slow: false); // pushed out by c
      await service.speak('c', slow: false); // still cached
      expect(fetcher.calls, ['normal:a', 'normal:b', 'normal:c', 'normal:a']);
    });

    test('does not remember a missing recording', () async {
      fetcher.answer = null;
      await service.speak('at my desk', slow: false);
      fetcher.answer = Uint8List.fromList([9]);
      await service.speak('at my desk', slow: false);
      expect(player.played, hasLength(1));
    });

    test('stop ends playback and the fallback voice', () async {
      player.hold = true;
      final speaking = service.speak('at my desk', slow: false);
      await Future<void>.delayed(Duration.zero);
      await service.stop();
      await speaking;
      expect(player.stops, 1);
      expect(device.stops, 1);
    });

    test(
      'speaking is dropped when stopped while the audio is loading',
      () async {
        fetcher.gate = Completer<Uint8List?>();
        final speaking = service.speak('at my desk', slow: false);
        await service.stop();
        fetcher.gate!.complete(Uint8List.fromList([1]));
        await speaking;
        expect(player.played, isEmpty);
        expect(device.spoken, isEmpty);
      },
    );
  });

  group('RemoteLessonGenerator.fetchAudio', () {
    RemoteLessonGenerator build(MockClient client, {_Tokens? tokens}) =>
        RemoteLessonGenerator(
          baseUrl: 'https://api.example.com/',
          tokens: tokens ?? _Tokens('saved.token'),
          client: client,
          retryPause: Duration.zero,
        );

    test(
      'asks for the text and speed with the token and returns the bytes',
      () async {
        late http.Request seen;
        final generator = build(
          MockClient((request) async {
            seen = request;
            return http.Response.bytes([82, 73, 70, 70], 200);
          }),
        );
        final bytes = await generator.fetchAudio('a cup of tea', slow: true);
        expect(bytes, [82, 73, 70, 70]);
        expect(seen.method, 'GET');
        expect(seen.url.path, '/v1/audio');
        expect(seen.url.queryParameters, {
          'text': 'a cup of tea',
          'speed': 'slow',
        });
        expect(seen.headers['authorization'], 'Bearer saved.token');
      },
    );

    test('is null when the server has no audio yet', () async {
      final generator = build(
        MockClient((_) async => http.Response('{"error":{"code":"x"}}', 404)),
      );
      expect(await generator.fetchAudio('hello', slow: false), isNull);
    });

    test('is null, and never throws, when the network fails', () async {
      final generator = build(
        MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(await generator.fetchAudio('hello', slow: false), isNull);
    });

    test('registers again when the token is rejected', () async {
      final tokens = _Tokens('old.token');
      var calls = 0;
      final generator = build(
        MockClient((request) async {
          calls++;
          if (request.url.path == '/v1/installs') {
            return http.Response(
              '{"installId":"i","token":"new.token"}',
              201,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.headers['authorization'] == 'Bearer old.token') {
            return http.Response('{"error":{"code":"unauthorized"}}', 401);
          }
          return http.Response.bytes([1, 2], 200);
        }),
        tokens: tokens,
      );
      expect(await generator.fetchAudio('hello', slow: false), [1, 2]);
      expect(tokens.token, 'new.token');
      expect(calls, 3);
    });
  });
}
