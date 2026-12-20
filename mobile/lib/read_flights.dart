/// Share only in-flight reads. Completed responses are never cached here.
class ReadFlights<T> {
  final _pending = <String, Future<T>>{};

  Future<T> run(String key, Future<T> Function() load) {
    final current = _pending[key];
    if (current != null) return current;
    late final Future<T> flight;
    flight = Future.sync(load).whenComplete(() {
      if (identical(_pending[key], flight)) _pending.remove(key);
    });
    _pending[key] = flight;
    return flight;
  }

  void invalidate() => _pending.clear();
}
