import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pishift_live/pishift_live.dart';

void main() {
  late List<http.Request> requests;
  late int status;
  late int reconnects;

  QualityReporter reporter() => QualityReporter(
    apiUrl: Uri.parse('https://live.test'),
    token: 'participant-jwt',
    client: MockClient((request) async {
      requests.add(request);
      return http.Response('{"data":{"accepted":1}}', status);
    }),
    sample: () async => QualitySample(at: DateTime.utc(2026, 12, 13), connectionType: 'udp', rttMs: 40),
    reconnects: () => reconnects,
  );

  setUp(() {
    requests = [];
    status = 202;
    reconnects = 0;
  });

  Map<String, dynamic> body(http.Request r) => jsonDecode(r.body) as Map<String, dynamic>;

  test('samples every 5 s and sends every 10 s with the participant token', () {
    fakeAsync((async) {
      final q = reporter()..start();
      async.elapse(const Duration(seconds: 10, milliseconds: 1));

      expect(requests, hasLength(1));
      final r = requests.single;
      expect(r.url.toString(), 'https://live.test/api/v1/quality');
      expect(r.headers['Authorization'], 'Bearer participant-jwt');
      expect(r.headers['Content-Type'], startsWith('application/json'));
      expect(body(r)['samples'], hasLength(2));
      expect(body(r).containsKey('reconnects'), isFalse);
      expect(q.pending, isEmpty);

      async.elapse(const Duration(seconds: 10));
      expect(requests, hasLength(2));
      q.stop();
      async.flushMicrotasks();
    });
  });

  test('keeps samples when sending fails and sends them with the next batch', () {
    fakeAsync((async) {
      status = 503;
      final q = reporter()..start();
      async.elapse(const Duration(seconds: 10, milliseconds: 1));
      expect(q.pending, hasLength(2));

      status = 202;
      async.elapse(const Duration(seconds: 10));
      expect(body(requests.last)['samples'], hasLength(4));
      expect(q.pending, isEmpty);
      q.stop();
      async.flushMicrotasks();
    });
  });

  test('never keeps more than 30 samples', () {
    fakeAsync((async) {
      status = 500;
      final q = reporter()..start();
      async.elapse(const Duration(minutes: 5));
      expect(q.pending.length, QualityReporter.maxSamples);
      q.stop();
      async.flushMicrotasks();
    });
  });

  test('drops samples the API will never accept', () {
    fakeAsync((async) {
      status = 401;
      final q = reporter()..start();
      async.elapse(const Duration(seconds: 10, milliseconds: 1));
      expect(q.pending, isEmpty);
      q.stop();
      async.flushMicrotasks();
    });
  });

  test('reports reconnects since the last accepted report only', () {
    fakeAsync((async) {
      final q = reporter()..start();
      reconnects = 2;
      async.elapse(const Duration(seconds: 10, milliseconds: 1));
      expect(body(requests.last)['reconnects'], 2);

      async.elapse(const Duration(seconds: 10));
      expect(body(requests.last).containsKey('reconnects'), isFalse);

      reconnects = 3;
      async.elapse(const Duration(seconds: 10));
      expect(body(requests.last)['reconnects'], 1);
      q.stop();
      async.flushMicrotasks();
    });
  });

  test('stop sends what is left', () {
    fakeAsync((async) {
      final q = reporter()..start();
      async.elapse(const Duration(seconds: 5, milliseconds: 1));
      expect(requests, isEmpty);

      q.stop();
      async.flushMicrotasks();
      expect(requests, hasLength(1));
      expect(body(requests.single)['samples'], hasLength(1));
      expect(q.isRunning, isFalse);
    });
  });
}
