import 'dart:async';

import 'package:aapna_gaon/read_flights.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only equal concurrent reads share a request', () async {
    final flights = ReadFlights<int>();
    var calls = 0;
    Future<int> read(String key) => flights.run(key, () async => ++calls);
    expect(await Future.wait([read('a'), read('a'), read('b')]), [1, 1, 2]);
    expect(await read('a'), 3);
  });

  test('failed reads are retried on demand', () async {
    final flights = ReadFlights<int>();
    await expectLater(
      flights.run('feed', () async => throw StateError('offline')),
      throwsStateError,
    );
    expect(await flights.run('feed', () async => 42), 42);
  });

  test(
    'a late completion cannot clear a newer flight after a write or login',
    () async {
      final flights = ReadFlights<int>();
      final old = flights.run('feed', () async => 1);
      flights.invalidate();
      final gate = Completer<int>();
      final current = flights.run('feed', () => gate.future);
      await old;
      expect(flights.run('feed', () async => 3), same(current));
      gate.complete(2);
      expect(await current, 2);
    },
  );
}
