import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'read_flights.dart';

typedef RowData = Map<String, dynamic>;
const device = MethodChannel('gaon/device');
const pilotUrl = 'https://aapno-gaon-mobile-pilot.vercel.app/api/v1';
const endpoint = String.fromEnvironment('API_URL');
const hostedPreview =
    bool.fromEnvironment('GAON_PREVIEW') && endpoint == pilotUrl;
final random = Random.secure();
String secret() => List.generate(
  32,
  (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String uuid() {
  final x = secret();
  return '${x.substring(0, 8)}-${x.substring(8, 12)}-4${x.substring(13, 16)}-a${x.substring(17, 20)}-${x.substring(20, 32)}';
}

class Client {
  final Directory directory;
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  final _reads = ReadFlights<RowData>();
  String? _admin;
  String? get admin => _admin;
  set admin(String? value) {
    if (_admin != value) _reads.invalidate();
    _admin = value;
  }

  void Function()? onSessionEnded;

  void endSession(String? token) {
    if (token == null || token != admin) return;
    admin = null;
    onSessionEnded?.call();
  }

  Future<void> logout() async {
    final token = admin;
    if (token == null) return;
    endSession(token);
    await _send('logout', const {}, token);
  }

  late final String installation;
  Client(this.directory) {
    final f = file('install');
    if (!f.existsSync()) f.writeAsStringSync(secret(), flush: true);
    installation = f.readAsStringSync();
  }
  File file(String name) {
    // Never show demo records or prefill a hosted report with a local draft.
    final base = name.split('.').first;
    final prefix = hostedPreview && base != 'prefs' && base != 'install'
        ? 'online-'
        : '';
    return File('${directory.path}/$prefix$name');
  }

  RowData read(String name) {
    try {
      return jsonDecode(file(name).readAsStringSync());
    } catch (_) {
      return {};
    }
  }

  void save(String name, RowData data) {
    file('$name.tmp').writeAsStringSync(jsonEncode(data), flush: true);
    file('$name.tmp').renameSync(file(name).path);
  }

  // Keep photos in separate draft files. The original single draft still works.
  List<RowData> drafts(bool assisted) {
    final base = assisted ? 'assistedDraft' : 'draft';
    final prefix = file(base).path;
    final result = <RowData>[];
    for (final f in directory.listSync(followLinks: false).whereType<File>()) {
      if (!f.path.startsWith(prefix)) continue;
      final suffix = f.path.substring(prefix.length);
      if (suffix.isNotEmpty && !RegExp(r'^-[0-9a-f-]{36}$').hasMatch(suffix))
        continue;
      final slot = base + suffix;
      final d = read(slot);
      if (d.isNotEmpty)
        result.add({
          'slot': slot,
          'description': d['description'],
          'queued': d['queued'] == true,
          'modified': f.lastModifiedSync(),
        });
    }
    result.sort((a, b) => b['modified'].compareTo(a['modified']));
    return result;
  }

  void saveDraft(String slot, RowData values, bool queued) {
    save(
      slot,
      {...values, 'queued': queued}
        ..remove('caller')
        ..remove('callback'),
    );
  }

  void removeDraft(String slot) {
    final f = file(slot);
    if (f.existsSync()) f.deleteSync();
  }

  // Bounded to this installation's client lifetime. Revalidate each read so
  // visibility changes, expiring blood requests and notice withdrawals win.
  final _snapshots = <String, RowData>{};

  Future<RowData> call(String action, [RowData fields = const {}]) async {
    final conditional =
        admin == null &&
        ((action == 'feed' && fields['home'] == true) ||
            action == 'localities' ||
            (action == 'village' &&
                const {'notice', 'area'}.contains(fields['kind']) &&
                (fields['offset'] ?? 0) == 0));
    if (!conditional) return _request(action, fields);
    final key = jsonEncode([action, fields]);
    final cached = _snapshots[key];
    final result = await _request(action, {
      ...fields,
      'conditional': true,
      if (cached != null) 'revision': cached['revision'],
    });
    if (cached != null &&
        result['unchanged'] == true &&
        result['revision'] == cached['revision']) {
      return cached;
    }
    if (result['revision'] is String && result['items'] is List) {
      if (_snapshots.length >= 8) _snapshots.remove(_snapshots.keys.first);
      _snapshots[key] = result;
    }
    return result;
  }

  Future<RowData> _request(String action, RowData fields) async {
    final session = admin;
    const reads = {
      'init',
      'feed',
      'queue',
      'summary',
      'board',
      'boardAdmin',
      'localities',
      'village',
    };
    if (!reads.contains(action)) {
      _reads.invalidate();
      try {
        return await _send(action, fields, session);
      } finally {
        _reads.invalidate();
      }
    }
    return _reads.run(jsonEncode([action, fields]), () async {
      try {
        return await _send(action, fields, session);
      } catch (e) {
        if (!(e is TimeoutException ||
            e is SocketException ||
            e is HttpException))
          rethrow;
        // Spread retries after a shared outage across a two-second window.
        await Future<void>.delayed(
          Duration(milliseconds: 1000 + random.nextInt(2001)),
        );
        if (session != admin) throw 'Session changed';
        return _send(action, fields, session);
      }
    });
  }

  Future<RowData> _send(String action, RowData fields, String? session) async {
    if (endpoint.isEmpty) throw 'Configure API_URL before building';
    final req = await http.postUrl(Uri.parse(endpoint));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    req.headers.set('x-installation', installation);
    if (session != null) req.headers.set('authorization', 'Bearer $session');
    req.add(utf8.encode(jsonEncode({...fields, 'action': action})));
    final response = await req.close().timeout(const Duration(seconds: 20));
    if (const {502, 503, 504}.contains(response.statusCode)) {
      await response.drain<void>().timeout(const Duration(seconds: 5));
      throw const HttpException('Service unavailable');
    }
    if (response.statusCode == 401) endSession(session);
    final body = jsonDecode(
      await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    );
    if (session != admin && action != 'logout') throw 'Session changed';
    if (response.statusCode != 200) throw body['error'] ?? 'Request failed';
    if (endpoint == pilotUrl) {
      final topics = <String>[
        if (body['issueTopic'] is String) body['issueTopic'],
        if (body['activity'] is List)
          for (final item in body['activity']) item['topic'],
      ];
      if (topics.isNotEmpty) unawaited(_follow(topics));
    }
    return body;
  }

  Future<void> _follow(List<String> topics) async {
    try {
      await device.invokeMethod('followIssues', topics);
    } catch (_) {
      // The next My issues refresh retries without replaying a write.
    }
  }
}
