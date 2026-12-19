part of 'main.dart';

// Keep only a one-bit error marker. A failed metrics upload must not block startup.
void observeSession() {
  if (!const bool.fromEnvironment('GAON_METRICS') || endpoint != pilotUrl)
    return;
  final previous = api.read('session-health')['error'];
  bool recorded = false;
  void record() {
    if (recorded) return;
    recorded = true;
    try {
      api.save('session-health', {'error': true});
    } catch (_) {}
  }

  final onFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    record();
    onFlutterError?.call(details);
  };
  final dispatcher = ui.PlatformDispatcher.instance;
  final onError = dispatcher.onError;
  dispatcher.onError = (error, stack) {
    record();
    return onError?.call(error, stack) ?? false;
  };
  try {
    api.save('session-health', {'error': false});
  } catch (_) {}
  if (previous is bool) unawaited(_reportSession(previous));
}

Future<void> _reportSession(bool error) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final request = await client.postUrl(
      Uri.parse(pilotUrl).resolve('session'),
    );
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'previous': error ? 'error' : 'clear'}));
    final response = await request.close().timeout(const Duration(seconds: 5));
    await response.drain<void>().timeout(const Duration(seconds: 5));
  } catch (_) {
    // Drop failed telemetry.
  } finally {
    client.close(force: true);
  }
}
