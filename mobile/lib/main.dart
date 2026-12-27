import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'client.dart';
import 'hindi_search.dart';
import 'translation.dart';
part 'metrics.dart';
part 'report.dart';
part 'navigation.dart';
part 'services.dart';
part 'change_password.dart';
part 'about.dart';
part 'wards.dart';
part 'art.dart';
part 'register.dart';
part 'board.dart';
part 'slips.dart';
part 'roll.dart';
part 'slip_layout.dart';

const navy = Color(0xff183047),
    rust = Color(0xffb74420),
    paper = Color(0xfffaf8f3),
    muted = Color(0xff56697a);
late Client api;
late bool hi;
String t(String en, String hindi) => hi ? hindi : en;
const labels = {
  'water': 'पानी',
  'roads': 'सड़क',
  'waste': 'कचरा',
  'drainage': 'नाली',
  'streetlights': 'सड़क की लाइट',
  'waterlogging': 'जलभराव',
  'stray-animals': 'आवारा पशु',
  'mosquito-control': 'मच्छर',
  'education': 'शिक्षा',
  'sanitation': 'सफ़ाई',
  'employment': 'रोज़गार',
  'housing-pensions': 'आवास व पेंशन',
  'other': 'अन्य',
  'notice': 'सूचनाएँ',
  'power': 'बिजली',
  'scheme': 'सरकारी योजनाएँ',
  'refer': 'विभाग को भेजा',
  'approve': 'प्रकाशित करें',
  'reject': 'अस्वीकार',
  'start': 'काम शुरू करें',
  'resolve': 'हल हुआ',
  'update': 'सूचना दें',
  'merge': 'जोड़ें',
  'confirm': 'पुष्टि करें',
  'reopen': 'फिर खोलें',
};
String label(String s) => hi && labels.containsKey(s)
    ? labels[s]!
    : s[0].toUpperCase() + s.substring(1).replaceAll('-', ' ');
String state(RowData x) => x['merged'] != null
    ? t('Merged', 'जोड़ा गया')
    : x['visibility'] == 'PENDING_REVIEW'
    ? t('Under review', 'समीक्षाधीन')
    : x['visibility'] == 'REJECTED'
    ? t('Declined', 'अस्वीकृत')
    : x['confirmed'] == true
    ? t('Confirmed', 'पुष्टि हुई')
    : x['status'] == 'RESOLVED'
    ? t('Resolved', 'हल हुआ')
    : x['status'] == 'IN_PROGRESS'
    ? t('In progress', 'काम जारी')
    : x['department'] != null
    ? t('Referred', 'विभाग को भेजा')
    : t('Open', 'दर्ज');
void message(BuildContext c, Object e) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          e is String
              ? e
              : t(
                  'Connection unavailable. Try again.',
                  'कनेक्शन उपलब्ध नहीं है। फिर कोशिश करें।',
                ),
        ),
      ),
    );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  api = Client(Directory((await device.invokeMethod<String>('directory'))!));
  hi = api.read('prefs')['hi'] ?? true;
  observeSession();
  appLocale.value = Locale(hi ? 'hi' : 'en');
  runApp(const VillageApp());
}

final appLocale = ValueNotifier<Locale>(const Locale('hi'));

class VillageApp extends StatelessWidget {
  const VillageApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Locale>(
    valueListenable: appLocale,
    builder: (_, language, child) => MaterialApp(
      locale: language,
      supportedLocales: const [Locale('hi'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      title: 'Aapna Gaon',
      theme: ThemeData(
        scaffoldBackgroundColor: paper,
        dividerColor: line,
        chipTheme: const ChipThemeData(
          backgroundColor: canvas,
          selectedColor: peach,
          side: BorderSide(color: line),
          shape: StadiumBorder(),
          labelStyle: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: navy,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: canvas,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: line),
          ),
        ),
        colorScheme: ColorScheme.fromSeed(seedColor: rust)
            .copyWith(primary: rust, surface: paper, onSurface: navy),
        splashFactory: InkRipple.splashFactory,
        appBarTheme: const AppBarTheme(
          backgroundColor: paper,
          foregroundColor: navy,
          scrolledUnderElevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: line),
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(44, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
      home: const Home(),
    ),
  );
}

String expiryLabel(dynamic x) {
  final end = DateTime.parse(x['expires'])
      .toLocal()
      .toString()
      .substring(0, 16);
  return t('Expires $end', 'समाप्ति $end');
}

bool currentBlood(dynamic x) =>
    x['expires'] == null ||
    DateTime.parse(x['expires']).isAfter(DateTime.now());
List restoreAlerts(List saved) => [
  for (final x in saved.take(50))
    x is String ? {'legacy': x, 'read': false} : x,
];
List currentAlerts(List saved, RowData snapshot) {
  final activity = snapshot['activity'];
  final offers = snapshot['offerUpdates'];
  final kept = <String>{};
  return saved.where((item) {
    if (item['blood'] != null) return true;
    final offer = item['ref'] == 'blood';
    final rows = offer ? offers : activity;
    if (rows is! List) return true;
    for (final row in rows) {
      if (item['ticket'] != null
          ? item['ticket'] != row['ticket']
          : offer || item['ref'] != row['ref'])
        continue;
      if (item['event'] != row['event'] ||
          (item['version'] != null && item['version'] != row['version']))
        return false;
      return kept.add(row['ticket']);
    }
    return false;
  }).toList();
}

String alertLabel(dynamic x) {
  if (x['legacy'] != null) return x['legacy'];
  final event = x['event'];
  if (event == 'OFFER')
    return t('A volunteer is ready to donate', 'एक रक्तदाता तैयार है');
  if (event == 'SHARED')
    return t(
      'Blood request · Contact available',
      'रक्त अनुरोध · संपर्क उपलब्ध है',
    );
  final action = switch (event) {
    'APPROVE' => t('Approved', 'मंज़ूर हुई'),
    'START' => t('Work started', 'काम शुरू हुआ'),
    'UPDATE' => t('Progress update', 'नई जानकारी'),
    'REFER' => t('Referred', 'विभाग को भेजी गई'),
    'MERGE' => t('Merged', 'शिकायतें जोड़ी गईं'),
    'REJECT' => t('Declined', 'अस्वीकृत'),
    'RESOLVE' => t('Resolved', 'हल हुआ'),
    'CONFIRM' => t('Resolution confirmed', 'समाधान की पुष्टि हुई'),
    'REOPEN' => t('Reopened', 'फिर से खोला गया'),
    _ => state(x),
  };
  return "${x['ref']} · ${label(x['category'])} · $action";
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> with WidgetsBindingObserver {
  RowData stats = api.read('summary');
  String? filter;
  String? get serviceKind => visit.section;
  int? area;
  bool onlyMine = false;
  final List<_Visit> history = [];
  var visit = _Visit(0);
  void service(String k) => navigate(2, section: k);

  Future<void> summary() async {
    try {
      final next = await api.call('summary');
      api.save('summary', next);
      if (mounted) setState(() => stats = next);
    } catch (_) {}
  }

  int get tab => visit.tab;
  int seq = 0;
  final scroll = ScrollController();
  bool newItems = false;
  String search = "";
  bool offline = false;
  bool popular = false, busy = false, more = false, failed = false;
  List items = [],
      wards = api.read('init')['wards'] ?? [],
      cats = api.read('init')['categories'] ?? [];
  List alerts = restoreAlerts(api.read('alerts')['items'] ?? []);
  List bloodRequests = [];
  Timer? bloodExpiryTimer;
  void recordAlerts(List news) {
    alerts = [...news, ...alerts].take(50).toList();
    api.save('alerts', {'items': alerts});
  }

  bool activeBlood(dynamic x) =>
      bloodRequests.any((r) => r['id'] == x['blood'] && currentBlood(r));
  bool unread(dynamic x) =>
      x['read'] != true && (x['blood'] == null || activeBlood(x));
  String bloodTitle(dynamic x) =>
      t("${x['title']} blood needed", "${x['title']} खून की ज़रूरत है");
  void syncBlood(RowData data) {
    if (!mounted || data['bloodRequests'] == null) return;
    final live = (data['bloodRequests'] as List).where(currentBlood).toList();
    final known = Set<String>.from(api.read('readBlood')['ids'] ?? [])
      ..addAll(alerts.map((x) => x['blood']).whereType<String>());
    final news = [
      for (final x in live)
        if (!known.contains(x['id']))
          {
            'blood': x['id'],
            'title': x['title'],
            'created': x['created'],
            'read': false,
          },
    ];
    setState(() {
      bloodRequests = live;
      final previous = alerts.length;
      alerts.removeWhere((item) => item['blood'] != null && !activeBlood(item));
      if (news.isNotEmpty || previous != alerts.length) recordAlerts(news);
    });
    api.save('readBlood', {
      'ids': [for (final x in live) x['id']],
    });
    bloodExpiryTimer?.cancel();
    final ends =
        live
            .where((x) => x['expires'] != null)
            .map((x) => DateTime.parse(x['expires']))
            .toList()
          ..sort();
    if (ends.isNotEmpty)
      bloodExpiryTimer = Timer(
        ends.first.difference(DateTime.now()),
        () => syncBlood({'bloodRequests': live}),
      );
    if (news.isNotEmpty && ModalRoute.of(context)?.isCurrent == true) {
      message(context, bloodTitle(news.first));
    }
  }

  Timer? timer;
  bool get admin => api.admin != null;

  void resetSession() {
    if (!mounted) return;
    ++seq;
    Navigator.of(context).popUntil((route) => route.isFirst);
    navigate(0, reset: true);
  }

  @override
  void initState() {
    super.initState();
    api.onSessionEnded = resetSession;
    WidgetsBinding.instance.addObserver(this);
    device.setMethodCallHandler((call) async {
      if (call.method == 'launchRoute') await openDestination(call.arguments);
    });
    init();
    timer = Timer.periodic(
      Duration(seconds: 51 + Random().nextInt(10)),
      (_) => refreshOnline(),
    );
    checkRelease();
  }

  DateTime? nextPushCheck;
  Future<void> configurePush() async {
    if (endpoint != pilotUrl || (!Platform.isAndroid && !Platform.isIOS))
      return;
    if (nextPushCheck?.isAfter(DateTime.now()) == true) return;
    nextPushCheck = DateTime.now().add(const Duration(minutes: 5));
    try {
      final request = await api.http.getUrl(
        Uri.parse(pilotUrl).resolve('/push.json'),
      );
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 || !mounted) return;
      final config =
          jsonDecode(body)[Platform.isIOS
              ? 'ios'
              : hostedPreview
              ? 'preview'
              : 'android'];
      if (config != null &&
          await device.invokeMethod<bool>('bloodPush', config) == true) {
        nextPushCheck = DateTime.now().add(const Duration(hours: 6));
      }
    } catch (_) {
      // Notification setup must never block the feed.
    }
  }

  DateTime? lastCheck;
  bool prompting = false, refreshing = false, initialized = false;

  Future<void> checkRelease() async {
    if (!hostedPreview ||
        !Platform.isAndroid ||
        prompting ||
        (lastCheck != null &&
            DateTime.now().difference(lastCheck!) < const Duration(hours: 6)))
      return;
    prompting = true;
    try {
      final installed = await device.invokeMethod<int>('previewVersion');
      if (installed == null) return;
      final req = await api.http.getUrl(
        Uri.parse(pilotUrl).resolve('/preview.json'),
      );
      req.followRedirects = false;
      final response = await req.close().timeout(const Duration(seconds: 10));
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;
      final manifest = jsonDecode(body) as Map<String, dynamic>;
      final next = manifest['versionCode'] as int;
      if (next <= installed) {
        lastCheck = DateTime.now();
        return;
      }
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
        return;
      lastCheck = DateTime.now();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(t('Aapna Gaon update', 'अपना गाँव का नया संस्करण')),
          content: Text(
            t(
              'Update this app in place? Android may ask you to allow installation. Your saved reports will stay on this phone.',
              'इसी ऐप को अपडेट करें? Android अनुमति माँग सकता है। आपकी सहेजी गई शिकायतें इसी फ़ोन पर रहेंगी।',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('Later', 'बाद में')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('Download', 'डाउनलोड करें')),
            ),
          ],
        ),
      );
      if (ok == true) {
        try {
          if (mounted) message(context, t('Downloading and verifying update…', 'अपडेट डाउनलोड और जाँच रहे हैं…'));
          await device.invokeMethod('downloadPreview', manifest);
        } catch (e) {
          if (mounted)
            message(
              context,
              t(
                'Update failed. Check your connection and installation permission.',
                'अपडेट नहीं हुआ। इंटरनेट और इंस्टॉल करने की अनुमति जाँचें।',
              ),
            );
        }
      }
    } catch (_) {
      // An unavailable release manifest must never block complaints.
    } finally {
      prompting = false;
    }
  }

  Future<void> refreshOnline() async {
    if (!mounted ||
        refreshing ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    refreshing = true;
    try {
      configurePush();
      checkRelease();
      if (!initialized && (admin || tab != 0 || search.isNotEmpty))
        await fetchInfo();
      if (mounted && !busy && ModalRoute.of(context)?.isCurrent == true) {
        if (tab == 2) {
          await visit.serviceKey.currentState?.refreshVisible();
        } else {
          final combined = !admin && tab == 0 && search.isEmpty;
          await load(background: true);
          if (combined) return;
        }
      }
      await checkUpdates();
    } finally {
      refreshing = false;
    }
  }

  Future<void> fetchInfo() async {
    try {
      final info = await api.call('init');
      api.save('init', info);
      initialized = true;
      if (mounted)
        setState(() {
          wards = info['wards'];
          cats = info['categories'];
        });
    } catch (_) {}
  }

  Future<void> init() async {
    configurePush();
    if (admin) await fetchInfo();
    await load();
    final id = await device.invokeMethod<String>('launchRoute');
    if (id != null) await openDestination(id);
  }

  Future<void> openDestination(String id) async {
    if (!mounted) return;
    if (id == 'report') {
      await compose();
      return;
    }
    if (id == 'register') {
      if (!admin) register();
      return;
    }
    if (RegExp(r'^AG-[0-9]{1,18}$').hasMatch(id)) {
      try {
        final data = await api.call('feed', {'mine': true, 'ref': id});
        if (!mounted) return;
        if ((data['items'] as List).isEmpty) {
          message(
            context,
            t('This report is unavailable', 'यह रिपोर्ट उपलब्ध नहीं है'),
          );
          return;
        }
        if (!admin) navigate(1);
        await detail(data['items'].first);
      } catch (e) {
        if (mounted) message(context, e);
      }
      return;
    }
    if (id == 'blood') {
      service('blood');
      return;
    }
    if (id == 'contact') {
      service('contact');
      return;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) refreshOnline();
  }

  @override
  void dispose() {
    api.onSessionEnded = null;
    timer?.cancel();
    bloodExpiryTimer?.cancel();
    scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int updateSequence = 0;
  Future<void> checkUpdates({RowData? snapshot, int? sequence}) async {
    if (admin ||
        !mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    try {
      final request = sequence ?? ++updateSequence;
      final res =
          snapshot ?? await api.call('feed', {'mine': true, 'activity': true});
      if (request != updateSequence) return;
      if (!mounted || admin) return;
      syncBlood(res);
      final seen = api.read('seen');
      final news = [];
      for (final x in [
        ...(res['activity'] ?? res['items'] as List),
        ...?res['offerUpdates'] as List?,
      ]) {
        final id = x['ticket'];
        final event = x['event'];
        if (seen[id] != null && seen[id] >= x['version']) continue;
        if ((seen[id] != null) ||
            (seen[id] == null && event != null && event != 'REPORT_CREATED')) {
          news.add({
            'ticket': id,
            'version': x['version'],
            'ref': x['ref'],
            'category': x['category'],
            'event': event,
            'read': false,
          });
        }
        seen[id] = x['version'];
      }
      api.save('seen', seen);
      final current = currentAlerts([...news, ...alerts], res);
      if (news.isNotEmpty || current.length != alerts.length) {
        setState(() {
          alerts = current;
          recordAlerts([]);
        });
      }
      if (news.isNotEmpty && mounted) {
        message(context, alertLabel(news.first));
        if (snapshot == null && tab != 2 && !busy) load(background: true);
      }
    } catch (_) {}
  }

  Future<void> load({
    bool append = false,
    bool background = false,
    bool showUpdates = false,
  }) async {
    final stamp = ++seq;
    if (!mounted) return;
    setState(() {
      busy = true;
      if (!append && !background) newItems = false;
      failed = false;
    });
    final mode = tab;
    try {
      if (mode == 2) return;
      final combined = !admin && mode == 0 && !append && search.isEmpty;
      final sequence = combined ? ++updateSequence : null;
      if (mode == 0 && !append && !combined) summary();
      final data = await api.call(admin && mode == 0 ? 'queue' : 'feed', {
        if (combined) 'home': true,
        'mine': mode == 1 || mode == 3 && onlyMine,
        if (mode == 1 && !append) 'activity': true,
        if (mode == 3) ...{'ward': area, 'stage': filter},
        if ((mode == 0 || mode == 3) && !admin)
          if (RegExp(r'^AG-[0-9]+$').hasMatch(search.toUpperCase()))
            'ref': search.toUpperCase()
          else
            'search': search,
        'popular': popular,
        if (append) 'exclude': [for (final row in items) row['ticket']],
      });
      if (!mounted || seq != stamp) return;
      final page = data['items'] as List;
      setState(() {
        if (background && !showUpdates && items.length > 30) {
          // Leave the visible list anchored until the reader chooses to refresh.
          newItems = jsonEncode(items.take(30).toList()) != jsonEncode(page);
        } else {
          if (!append) newItems = false;
          final existing = append
              ? items.map((x) => x['ticket']).toSet()
              : <dynamic>{};
          items = [
            if (append) ...items,
            for (final x in page)
              if (existing.add(x['ticket'])) x,
          ];
          more = page.length == 30;
        }
      });
      if (combined) {
        // Keep personalized activity, private offer updates and topic IDs off disk.
        api.save('feed', {'items': page});
        if (data['home'] case final RowData home) {
          final info = home['init'] as RowData;
          final next = <String, dynamic>{'notice': home['notice']};
          if (!initialized ||
              jsonEncode(info) != jsonEncode(api.read('init'))) {
            api.save('init', info);
          }
          if (jsonEncode(stats) != jsonEncode(next)) api.save('summary', next);
          setState(() {
            initialized = true;
            wards = info['wards'];
            cats = info['categories'];
            stats = next;
          });
          await checkUpdates(snapshot: data, sequence: sequence);
        } else {
          // A rolled-back backend still understands the original feed.
          syncBlood(data);
          if (!initialized) await fetchInfo();
          await summary();
          await checkUpdates(sequence: sequence);
        }
      }
    } catch (e) {
      if (mounted && seq == stamp)
        setState(() {
          failed = true;
          offline = e is SocketException || e is TimeoutException;
          if (!background && !append) more = false;
          if (!append && !background)
            items = mode == 0 && !admin && search.isEmpty
                ? api.read('feed')['items'] ?? []
                : [];
        });
    } finally {
      if (mounted && stamp == seq) setState(() => busy = false);
    }
  }

  void remember() {
    FocusManager.instance.primaryFocus?.unfocus();
    visit
      ..filter = filter
      ..area = area
      ..onlyMine = onlyMine
      ..popular = popular
      ..search = search
      ..items = items
      ..more = more
      ..failed = failed
      ..newItems = newItems;
    history.add(visit);
  }

  void back() {
    if (!mounted || history.isEmpty) return;
    if (visit.admin != admin || history.last.admin != admin) {
      navigate(0, reset: true);
      return;
    }
    if (visit.voterKey?.currentState?.closeDetail() == true) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      ++seq; // Ignore responses still arriving for the view being left.
      visit = history.removeLast();
      filter = visit.filter;
      area = visit.area;
      onlyMine = visit.onlyMine;
      popular = visit.popular;
      search = visit.search;
      items = visit.items;
      more = visit.more;
      failed = visit.failed;
      newItems = visit.newItems;
      busy = false;
    });
    if (tab != 2) load(background: true);
  }

  void register({String? stage, int? ward, bool mine = false}) {
    if (tab != 3) {
      remember();
      visit = _Visit(3);
      search = '';
    }
    filter = stage;
    area = ward;
    onlyMine = mine;
    items = [];
    more = newItems = false;
    load();
  }

  void navigate(int i, {String? section, bool reset = false}) {
    if (reset || i == 0 && tab != 0) {
      history.clear();
      visit = _Visit(reset ? i : 0);
      filter = null;
      area = null;
      onlyMine = popular = false;
    } else if (tab != i || section != serviceKind) {
      remember();
      visit = _Visit(i, section: section);
    }
    setState(() {
      items = [];
      newItems = false;
      search = '';
      more = false;
    });
    load();
  }

  int queuedCount = api.drafts(false).where((x) => x['queued'] == true).length;
  Future<void> compose() async {
    if (wards.isEmpty) {
      await init();
      if (wards.isEmpty || !mounted) {
        if (mounted)
          message(
            context,
            t(
              'Connect once to load villages',
              'गाँव लोड करने के लिए इंटरनेट जोड़ें',
            ),
          );
        return;
      }
    }
    if (!mounted) return;
    final assisted = admin;
    final drafts = api.drafts(assisted);
    final fresh = "${assisted ? 'assistedDraft' : 'draft'}-${uuid()}";
    String? slot = fresh;
    if (drafts.isNotEmpty) {
      slot = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        builder: (c) => ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(t('New report', 'नई रिपोर्ट')),
              onTap: () => Navigator.pop(c, fresh),
            ),
            for (final draft in drafts)
              ListTile(
                leading: Icon(
                  draft['queued'] ? Icons.outbox_outlined : Icons.edit_note,
                ),
                title: Text(
                  draft['description'] == ''
                      ? t('Untitled', 'बिना शीर्षक')
                      : draft['description'] ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  draft['queued']
                      ? t(
                          'Queued · Review before sending',
                          'कतार में · भेजने से पहले जाँचें',
                        )
                      : t('Draft', 'ड्राफ़्ट'),
                ),
                onTap: () => Navigator.pop(c, draft['slot']),
              ),
          ],
        ),
      );
    }
    if (!mounted || slot == null || assisted != admin) return;
    final selected = slot;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => Report(wards, cats, assisted, selected),
      ),
    );
    if (mounted)
      setState(
        () => queuedCount = api
            .drafts(false)
            .where((x) => x['queued'] == true)
            .length,
      );
    if (mounted && saved == true) {
      navigate(admin ? 0 : 1);
      checkUpdates();
    }
  }

  Future<void> access() async {
    if (admin) {
      try {
        await api.logout();
      } catch (e) {
        if (mounted) message(context, e);
      }
      return;
    } else {
      final result = await fields(
        context,
        t('Admin sign in', 'प्रशासक लॉगिन'),
        endpoint.contains('aapno-gaon-mobile-pilot.vercel.app')
            ? {
                'password': t(
                  'Password or one-time code',
                  'पासवर्ड या एक बार का कोड',
                ),
              }
            : {
                'email': t('Email', 'ईमेल'),
                'password': t('Password', 'पासवर्ड'),
              },
      );
      if (result == null) return;
      try {
        result.putIfAbsent('email', () => 'admin@pilot.local');
        api.admin = (await api.call('login', result))['token'];
      } catch (e) {
        if (mounted) message(context, e);
        return;
      }
    }
    if (mounted) navigate(2, reset: true);
  }

  final scaffoldKey = GlobalKey<ScaffoldState>();
  bool drawerOpen = false;

  void markRead(dynamic item) {
    if (!unread(item)) return;
    setState(() {
      item['read'] = true;
      recordAlerts([]);
    });
  }

  Widget notificationDrawer() {
    final heading = t('Notifications', 'सूचनाएँ');
    return Drawer(
      semanticLabel: heading,
      width: (MediaQuery.sizeOf(context).width * .9).clamp(0.0, 420.0),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 8, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      heading,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('Close', 'बंद करें'),
                    onPressed: () => scaffoldKey.currentState?.closeEndDrawer(),
                    icon: const Icon(Icons.close_rounded, color: navy),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: alerts.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              color: muted,
                              size: 40,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              t('No notifications', 'कोई सूचना नहीं'),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      primary: false,
                      itemCount: alerts.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Color(0xffe5e9ed)),
                      itemBuilder: (_, i) => notificationRow(alerts[i]),
                    ),
            ),
            if (alerts.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    if (alerts.any(unread))
                      TextButton(
                        onPressed: () => setState(() {
                          for (final item in alerts) {
                            item['read'] = true;
                          }
                          recordAlerts([]);
                        }),
                        child: Text(t('Mark all read', 'सभी को पढ़ा मानें')),
                      ),
                    TextButton(
                      onPressed: () async {
                        final snapshot = alerts.toList();
                        final clear = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            scrollable: true,
                            title: Text(
                              t('Clear notifications?', 'सूचनाएँ हटाएँ?'),
                            ),
                            content: Text(
                              t(
                                'This cannot be undone.',
                                'हटाई गई सूचनाएँ वापस नहीं आएँगी।',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: Text(t('Cancel', 'रद्द करें')),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: Text(t('Clear', 'हटाएँ')),
                              ),
                            ],
                          ),
                        );
                        if (!mounted || clear != true) return;
                        setState(() {
                          alerts.removeWhere(snapshot.contains);
                          recordAlerts([]);
                        });
                      },
                      child: Text(
                        t('Clear history', 'इतिहास हटाएँ'),
                        style: const TextStyle(color: muted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget notificationRow(dynamic item) {
    final fresh = unread(item);
    final blood = item['blood'] != null;
    final String? target = blood ? 'blood' : item['ref'];
    final title = blood
        ? t('Blood request · ', 'रक्त अनुरोध · ') + item['title']
        : alertLabel(item);
    return Material(
      color: fresh ? const Color(0xfff0f3f6) : Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        leading: CircleAvatar(
          radius: 19,
          backgroundColor: blood
              ? const Color(0xffffebe6)
              : fresh
              ? Colors.white
              : const Color(0xfff0f3f6),
          child: Icon(
            blood ? Icons.bloodtype_outlined : Icons.assignment_outlined,
            size: 21,
            color: blood ? rust : navy,
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 15,
            color: fresh ? navy : muted,
            fontWeight: fresh ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
        subtitle: blood
            ? Text(
                "${whenPosted(item['created'])} · ${activeBlood(item) ? t('View board', 'बोर्ड देखें') : t('No longer listed', 'सूची में नहीं है')}",
              )
            : null,
        trailing: fresh
            ? IconButton(
                tooltip: t('Unread · Mark as read', 'अपठित · पढ़ा मानें'),
                icon: const Icon(Icons.circle, size: 10, color: rust),
                onPressed: () => markRead(item),
              )
            : Icon(
                Icons.done_rounded,
                size: 18,
                color: muted,
                semanticLabel: t('Read', 'पढ़ा गया'),
              ),
        onTap: () {
          markRead(item);
          if (target == null) return;
          scaffoldKey.currentState?.closeEndDrawer();
          openDestination(target);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final twoColumns = MediaQuery.sizeOf(context).width >= 880;
    final order = admin ? [2, 0, 4, 1] : [0, 3, 4, 1, 2];
    void go(int i) {
      final target = order[i];
      if (target == 4) {
        compose();
        return;
      }
      if (admin && target == 2 && serviceKind != null) {
        navigate(2, reset: true);
        return;
      }
      if (target == tab) {
        if (serviceKind != null || search.isNotEmpty) back();
        return;
      }
      if (target == 3) {
        register();
        return;
      }
      navigate(target);
    }

    final names = [
      admin ? t('Queue', 'कार्य') : t('Home', 'होम'),
      t('My issues', 'मेरी रिपोर्ट'),
      admin ? t('Dashboard', 'डैशबोर्ड') : t('Village', 'गाँव'),
      t('Register', 'रजिस्टर'),
      t('Report', 'शिकायत'),
    ];
    final icons = [
      Icons.home_outlined,
      Icons.bookmark_border_rounded,
      Icons.grid_view_rounded,
      Icons.list_alt,
      Icons.add,
    ];
    final body = Stack(
      fit: StackFit.expand,
      children: [
        for (final entry in [...history, visit])
          if (entry.tab == 2)
            Offstage(
              key: ObjectKey(entry),
              offstage: entry != visit,
              child: TickerMode(
                enabled: entry == visit,
                child: ExcludeFocus(
                  excluding: entry != visit,
                  child: Services(
                    admin,
                    access,
                    key: entry.serviceKey,
                    initial: entry.section,
                    onSelect: (key) {
                      if (admin && key == 'queue') {
                        navigate(0);
                        return;
                      }
                      if (admin && key == 'assist') {
                        compose();
                        return;
                      }
                      service(key);
                    },
                    back: back,
                    voterKey: entry.voterKey,
                    openWard: (ward) => register(ward: ward),
                  ),
                ),
              ),
            ),
        if (tab != 2)
          RefreshIndicator(
            onRefresh: () => load(),
            child: CustomScrollView(
              key: PageStorageKey(visit.scrollKey),
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (tab == 0 && search.isEmpty)
                  SliverToBoxAdapter(
                    child: BannerArt(admin: admin, onTap: () => compose()),
                  ),
                if (tab == 0 && !admin && search.isEmpty && !failed)
                  for (final x in bloodRequests)
                    SliverToBoxAdapter(
                      child: Card(
                        color: const Color(0xffffeee9),
                        margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                        child: ListTile(
                          leading: const Icon(
                            Icons.bloodtype,
                            color: rust,
                            size: 32,
                          ),
                          title: Text(
                            bloodTitle(x),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: navy,
                            ),
                          ),
                          subtitle: Text(
                            [
                              whenPosted(x['created']),
                              if (x['expires'] != null) expiryLabel(x),
                              t(
                                'View request and help',
                                'अनुरोध देखें और मदद करें',
                              ),
                            ].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => service('blood'),
                        ),
                      ),
                    ),
                if (!admin && queuedCount > 0 && (tab == 0 || tab == 1))
                  SliverToBoxAdapter(
                    child: ListTile(
                      leading: const Icon(Icons.outbox_outlined),
                      title: Text(
                        t(
                          '$queuedCount queued · Review before sending',
                          '$queuedCount कतार में · भेजने से पहले जाँचें',
                        ),
                      ),
                      onTap: () => compose(),
                    ),
                  ),
                if (tab == 0)
                  SliverToBoxAdapter(child: admin ? adminStats() : overview()),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 14, 10),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            tab == 1
                                ? names[1]
                                : admin
                                ? t('Priority queue', 'प्राथमिकता')
                                : tab == 3
                                ? names[3]
                                : t('Village feed', 'गाँव की समस्याएँ'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 21,
                            ),
                          ),
                        ),
                        if ((tab == 0 || tab == 3) && !admin)
                          PopupMenuButton<bool>(
                            initialValue: popular,
                            onSelected: (v) {
                              popular = v;
                              items = [];
                              load();
                            },
                            itemBuilder: (_) => [
                              for (final v in [false, true])
                                PopupMenuItem(
                                  value: v,
                                  child: Text(
                                    v
                                        ? t(
                                            'Most affected',
                                            'सर्वाधिक प्रभावित',
                                          )
                                        : t('Latest', 'नई रिपोर्ट'),
                                  ),
                                ),
                            ],
                            child: Row(
                              children: [
                                Text(
                                  popular
                                      ? t('Most affected', 'सर्वाधिक प्रभावित')
                                      : t('Latest', 'नई रिपोर्ट'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Icon(Icons.expand_more),
                              ],
                            ),
                          ),
                        if (tab == 1 && !admin)
                          IconButton(
                            onPressed: () => compose(),
                            tooltip: t('Report a problem', 'समस्या दर्ज करें'),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                      ],
                    ),
                  ),
                ),
                if (tab == 3) SliverToBoxAdapter(child: filters()),
                if (search.isNotEmpty)
                  SliverToBoxAdapter(
                    child: ListTile(
                      title: Text(search),
                      leading: const Icon(Icons.search),
                      trailing: IconButton(
                        tooltip: t('Clear search', 'खोज हटाएँ'),
                        icon: const Icon(Icons.close),
                        onPressed: back,
                      ),
                    ),
                  ),
                if (busy)
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
                if (failed)
                  SliverToBoxAdapter(
                    child: TextButton(
                      onPressed: () => load(),
                      child: Text(
                        offline
                            ? t(
                                'Offline · Tap to retry',
                                'ऑफ़लाइन · फिर कोशिश करें',
                              )
                            : t(
                                'Request failed · Tap to retry',
                                'अनुरोध विफल · फिर कोशिश करें',
                              ),
                      ),
                    ),
                  ),
                if (items.isEmpty &&
                    !busy &&
                    !failed &&
                    !(tab == 0 &&
                        !admin &&
                        search.isEmpty &&
                        !failed &&
                        bloodRequests.isNotEmpty))
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(36),
                      child: Text(
                        tab != 1
                            ? t(
                                'No matching public reports yet. Check My issues for pending reports.',
                                'यहाँ कोई प्रकाशित शिकायत नहीं है। समीक्षा के लिए भेजी शिकायत मेरी रिपोर्ट में देखें।',
                              )
                            : t(
                                'Reports and issues you support on this device will appear here.',
                                'इस डिवाइस की रिपोर्ट और समर्थन यहाँ दिखेंगे।',
                              ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                SliverList.builder(
                  itemCount: twoColumns
                      ? (items.length + 1) ~/ 2
                      : items.length,
                  itemBuilder: (_, i) => twoColumns
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: card(items[i * 2])),
                            Expanded(
                              child: i * 2 + 1 < items.length
                                  ? card(items[i * 2 + 1])
                                  : const SizedBox(),
                            ),
                          ],
                        )
                      : card(items[i]),
                ),
                if (more)
                  SliverToBoxAdapter(
                    child: TextButton(
                      onPressed: busy ? null : () => load(append: true),
                      child: Text(t('More', 'और देखें')),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
              ],
            ),
          ),
      ],
    );
    return PopScope<Object?>(
      canPop: drawerOpen || history.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !drawerOpen) back();
      },
      child: _scaffold(body, wide, order, go, names, icons),
    );
  }

  Widget _scaffold(
    Widget body,
    bool wide,
    List<int> order,
    ValueChanged<int> go,
    List<String> names,
    List<IconData> icons,
  ) {
    final residentHome = !admin && tab == 0 && search.isEmpty;
    return Scaffold(
      key: scaffoldKey,
      endDrawer: admin ? null : notificationDrawer(),
      onEndDrawerChanged: (open) => setState(() => drawerOpen = open),
      floatingActionButton: newItems && tab != 2
          ? FloatingActionButton.extended(
              onPressed: busy
                  ? null
                  : () async {
                      // Only reset position once a replacement page has arrived.
                      await load(background: true, showUpdates: true);
                      if (mounted && !failed && scroll.hasClients)
                        scroll.jumpTo(0);
                    },
              icon: const Icon(Icons.arrow_upward),
              label: Text(t('Show updates', 'नई जानकारी देखें')),
            )
          : null,
      appBar: !residentHome && !admin ? null : AppBar(
        titleSpacing: 16,
        title: admin ? Text(t('Admin', 'प्रशासक')) : Row(
          children: [
            const Icon(Icons.holiday_village_rounded, color: rust, size: 27),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                t('Aapna Gaon', 'अपना गाँव'),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.7,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (residentHome)
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: t('Search', 'खोजें'),
              onPressed: () async {
                final input = await fields(
                  context,
                  t('Find an issue', 'समस्या खोजें'),
                  {
                    'q': t(
                      'Problem, village or ticket',
                      'समस्या, गाँव या टिकट',
                    ),
                  },
                );
                if (input != null && mounted) {
                  if (search.isEmpty) {
                    remember();
                    visit = _Visit(tab);
                  }
                  search = input['q'];
                  items = [];
                  load();
                }
              },
            ),
          TextButton(
            onPressed: () {
              setState(() => hi = !hi);
              appLocale.value = Locale(hi ? 'hi' : 'en');
              api.save('prefs', {'hi': hi});
            },
            child: Text(
              hi ? 'EN' : 'हिन्दी',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: admin
                ? t('Sign out', 'लॉग आउट')
                : t('Notifications', 'सूचनाएँ'),
            onPressed: admin
                ? access
                : () {
                    scaffoldKey.currentState?.openEndDrawer();
                    checkUpdates();
                  },
            icon: Badge(
              isLabelVisible: alerts.any(unread) && !admin,
              child: Icon(admin ? Icons.logout : Icons.notifications_outlined),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: order.indexOf(tab),
                onDestinationSelected: go,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final i in order)
                    NavigationRailDestination(
                      icon: Icon(icons[i]),
                      label: Text(names[i]),
                    ),
                ],
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1150),
                  child: body,
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              height: 72,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
              selectedIndex: order.indexOf(tab),
              onDestinationSelected: go,
              indicatorColor: peach,
              backgroundColor: Colors.white,
              destinations: [
                for (final i in order)
                  NavigationDestination(
                    icon: i == 4
                        ? const CircleAvatar(
                            radius: 19,
                            backgroundColor: rust,
                            child: Icon(Icons.add, color: Colors.white),
                          )
                        : Icon(icons[i]),
                    label: names[i],
                  ),
              ],
            ),
    );
  }

  Widget card(RowData x) {
    final open = x['visibility'] == 'APPROVED' && x['status'] != 'RESOLVED';
    final color = x['status'] == 'RESOLVED'
        ? pine
        : x['department'] != null
        ? const Color(0xff785329)
        : x['status'] == 'IN_PROGRESS'
        ? sky
        : rust;
    final canSupport =
        !admin && open && x['mine'] != true && x['supported'] != true;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: InkWell(
        onTap: () => detail(x),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: color.withAlpha(22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      state(x),
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    label(x['category']),
                    style: const TextStyle(color: muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              PublishedText(
                x['description'],
                hindi: hi,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              PublishedText(
                x['place'] ?? '',
                hindi: hi,
                prefix:
                    village(x['village']) +
                    ((x['place'] ?? '') == '' ? '' : ' · '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (tab == 1 && !admin && x['mine'] == true)
                    t('Reported by you', 'आपकी शिकायत')
                  else if (tab == 1 && !admin && x['supported'] == true)
                    t('Supported by you', 'आपका समर्थन'),
                  x['ref'],
                  whenPosted(x['created']),
                ].whereType<String>().join(' · '),
                style: const TextStyle(color: muted, fontSize: 13),
              ),
              if (x['before'] == true)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: PublicPhoto(
                    x['ticket'],
                    thumbnail: true,
                    key: ValueKey(x['ticket']),
                  ),
                ),
              if (x['latest'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    x['latest'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted),
                  ),
                ),
              if (x['due'] != null && open)
                Text(
                  '${x['late'] == true ? t('Overdue', 'देरी') : t('Due', 'समय सीमा')} · ${x['due']}',
                  style: TextStyle(color: x['late'] == true ? rust : navy),
                ),
              const Divider(height: 22, color: line),
              Row(
                children: [
                  const Icon(Icons.people_outline, size: 20, color: muted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${x["affected"]} ${t("affected", "प्रभावित")}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (canSupport)
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            backgroundColor: peach,
                            foregroundColor: rust,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            minimumSize: const Size(48, 44),
                          ),
                          onPressed: () => support(x),
                          child: Text(t('Same issue', 'मेरी भी यही समस्या है')),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: TextButton(
                        onPressed: () => detail(x),
                        child: Text(
                          admin && x['visibility'] == 'PENDING_REVIEW'
                              ? t('Review', 'समीक्षा करें')
                              : tab == 1 && !admin
                              ? t('Track status', 'स्थिति देखें')
                              : x['supported'] == true
                              ? t('Supported ✓', 'समर्थित ✓')
                              : t('Details →', 'विवरण →'),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> support(RowData x) async {
    try {
      await api.call('support', {'ticket': x['ticket']});
      if (mounted) {
        message(context, t('Added to My issues', 'मेरी रिपोर्ट में जोड़ा'));
        await load();
        checkUpdates();
      }
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> detail(RowData x) async {
    final ticket = x['ticket'];
    final approved = x['visibility'] == 'APPROVED',
        resolved = x['status'] == 'RESOLVED';
    final ops = <String>[
      if (admin && !resolved && tab == 0) ...[
        if (!approved) ...[
          'approve',
          'reject',
        ] else ...[
          if (x['status'] == 'SUBMITTED') 'start' else 'resolve',
          'update',
          'refer',
        ],
        'merge',
      ],
      if (!admin &&
          x['mine'] == true &&
          resolved &&
          x['confirmed'] != true) ...[
        'confirm',
        'reopen',
      ],
    ];
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (x['ref'] != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        x['ref'],
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (approved && endpoint.startsWith('https://'))
                      IconButton(
                        tooltip: t('Share public link', 'लिंक साझा करें'),
                        icon: const Icon(Icons.share_outlined),
                        onPressed: () async {
                          final link = Uri.parse(endpoint)
                              .resolve('/report.html?ref=${x["ref"]}')
                              .toString();
                          try {
                            await device.invokeMethod('share', link);
                          } catch (_) {
                            await Clipboard.setData(ClipboardData(text: link));
                            if (ctx.mounted)
                              message(ctx, t('Link copied', 'लिंक कॉपी हुआ'));
                          }
                        },
                      ),
                  ],
                ),
              if (admin || x['ref'] == null)
                SelectableText(
                  ticket,
                  style: const TextStyle(
                    color: rust,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(iconFor(x['category']), size: 20, color: rust),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        label(x['category']),
                        village(x['village']),
                        state(x),
                      ].join(' · '),
                      style: const TextStyle(
                        color: muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              PublishedText(
                x['description'],
                hindi: hi,
                allowOriginal: true,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (x['department'] != null)
                PublishedText(
                  x['department'],
                  hindi: hi,
                  prefix: t('Referred to · ', 'विभाग · '),
                ),
              if (x['place'] != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.place_outlined, size: 18, color: muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: PublishedText(
                          x['place'],
                          hindi: hi,
                          style: const TextStyle(color: muted),
                        ),
                      ),
                    ],
                  ),
                ),
              if (x['due'] != null && !resolved)
                Text('${t('Due', 'समय सीमा')} · ${x['due']}'),
              if (x['before'] == true) ...[
                Text(t('Before', 'पहले')),
                PublicPhoto(ticket),
              ],
              if (admin && x['caller'] != null) Text(x['caller']),
              if (admin && x['callback'] != null) SelectableText(x['callback']),
              if (x['landmark'] != null) Text(x['landmark']),
              if (x['merged'] != null) SelectableText('→ ${x["merged"]}'),
              if (x['photo'] == true || x['evidence'] == true)
                for (final type in [
                  if (x['photo'] == true) 'original',
                  if (x['evidence'] == true) 'evidence',
                ])
                  ExpansionTile(
                    title: Text(
                      type == 'original'
                          ? t('Private photo', 'निजी फ़ोटो')
                          : t('Resolution photo', 'समाधान फ़ोटो'),
                    ),
                    children: [
                      FutureBuilder(
                        future: api.call(type, {'ticket': ticket}),
                        builder: (_, s) => s.hasData
                            ? Image.memory(base64Decode(s.data!['image']))
                            : Text(
                                s.hasError ? t('Unavailable', 'अनुपलब्ध') : '…',
                              ),
                      ),
                    ],
                  ),
              const Divider(),
              Text(
                t('Progress', 'शिकायत की स्थिति'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              FutureBuilder(
                future: api.call(admin ? 'adminHistory' : 'history', {
                  'ticket': ticket,
                }),
                builder: (_, s) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (s.hasError)
                      Text(t('History unavailable', 'इतिहास उपलब्ध नहीं')),
                    for (final e in (s.data?['items'] as List? ?? []).reversed)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: leaf,
                          child: Icon(
                            switch (e['event']) {
                              'RESOLVE' || 'CONFIRM' => Icons.done_rounded,
                              'START' => Icons.build_outlined,
                              'REFER' => Icons.forward_outlined,
                              _ => Icons.history_rounded,
                            },
                            color: pine,
                            size: 18,
                          ),
                        ),

                        title: Text(
                          eventName(e['event']),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: e['note'] == null
                            ? null
                            : PublishedText(
                                e['note'],
                                hindi: hi,
                                allowOriginal: true,
                              ),
                        trailing: Text(e['created'].substring(0, 10)),
                      ),
                  ],
                ),
              ),
              if (approved && !admin && x['ward'] != null)
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'related'),
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(
                    t(
                      'Other reports in this village',
                      'इस गाँव की दूसरी शिकायतें',
                    ),
                  ),
                ),
              if (ops.contains('confirm'))
                Text(
                  t('Has this been fixed?', 'क्या आपकी समस्या हल हो गई है?'),
                ),
              if (!admin &&
                  approved &&
                  !resolved &&
                  x['mine'] != true &&
                  x['supported'] != true)
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'support'),
                  child: Text(
                    t('I have the same issue', 'मेरी भी यही समस्या है'),
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final op in ops)
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, op),
                      child: Text(label(op)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'related') {
      register(ward: x['ward']);
      return;
    }
    if (action == 'support') {
      await support(x);
      return;
    }
    RowData args = {'ticket': ticket, 'version': x['version']};
    if (action == 'approve') {
      final review = await fields(
        context,
        t(
          'Check for personal data before publishing',
          'प्रकाशन से पहले निजी जानकारी जाँचें',
        ),
        {
          'publicDescription': t('Public description', 'सार्वजनिक विवरण'),
          'place': t(
            'Public landmark (optional)',
            'सार्वजनिक पहचान स्थल (वैकल्पिक)',
          ),
        },
        initial: {'publicDescription': x['preview'] ?? x['description']},
        reviewPhoto: x['consent'] == true ? ticket : null,
      );
      if (review == null || !mounted) return;
      final publish = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(t('Public preview', 'सार्वजनिक पूर्वावलोकन')),
          content: Text(
            [
              review['publicDescription'],
              review['place'],
            ].whereType<String>().join('\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('Publish', 'प्रकाशित करें')),
            ),
          ],
        ),
      );
      if (publish != true || !mounted) return;
      args.addAll(review);
    }
    if (!['approve', 'confirm', 'reopen'].contains(action)) {
      final input = await fields(
        context,
        label(action),
        action == 'merge'
            ? {'target': t('Target ticket ID', 'मुख्य टिकट नंबर')}
            : {
                'note': action == 'refer'
                    ? t('Department name', 'विभाग का नाम')
                    : action == 'reject'
                    ? t('Private reason', 'निजी कारण')
                    : t('Public update', 'सार्वजनिक जानकारी'),
                if (['start', 'update', 'refer'].contains(action))
                  'due': t(
                    'Due YYYY-MM-DD (optional)',
                    'समय सीमा YYYY-MM-DD (वैकल्पिक)',
                  ),
              },
        photo: action == 'resolve',
      );
      if (input == null) return;
      args.addAll(input);
    }
    try {
      await api.call(action, args);
      if (mounted) load();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }
}
