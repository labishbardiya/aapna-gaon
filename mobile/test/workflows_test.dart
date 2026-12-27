import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';

const wards = [
  {'id': 1, 'name': 'Village A'},
  {'id': 2, 'name': 'Village B'},
];

class LocalClient extends Client {
  LocalClient(super.directory);
  final files = <RowData>[];
  final calls = <String>[];
  RowData lastFeed = {};
  List<RowData> boardCounts = [];
  List<RowData> boardItems = [];
  List<RowData> completedWork = [];
  bool offline = false;
  bool recovered = false;
  int count = 0;
  Completer<RowData>? pendingQueue;
  @override
  Future<void> logout() async => endSession(admin);
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    calls.add(action);
    if(action=='login')return {'token':'test'};
    if(action=='changePassword')return {'changed':true};
    if (action == 'queue' && pendingQueue != null) return pendingQueue!.future;
    if (offline) throw const SocketException('offline');
    if (action == 'board') return {'items': boardItems, 'counts': boardCounts};
    if (action == 'village' && fields['kind'] == 'work') {
      return {'items': completedWork};
    }
    if (action == 'summary') {
      return {
        'total': 1234,
        'active': 123,
        'done': 321,
        'late': 42,
        'days': 8,
        'notice': {'title': 'Village news', 'detail': 'Demo'},
      };
    }
    if (action == 'init')
      return {
        'wards': wards,
        'categories': ['water', 'roads'],
      };
    if (action == 'receipt' && recovered) return {'ref':'AG-42'};
    if (action == 'file') {
      files.add(fields);
      if (files.length == 1) throw const SocketException('lost response');
      return {'ref': 'AG-42'};
    }
    if (action == 'feed' && fields['activity'] != true) {
      lastFeed = fields;
      final excluded = fields['exclude'] ?? [];
      return {
        'items': [
          for (int i = count; i > 0; i--)
            if (!excluded.contains('t$i'))
              {
                'ticket': 't$i',
                'ref': 'AG-$i',
                'created': '2026-01-01T00:00:00Z',
                'category': 'water',
                'village': 'Village A',
                'description': 'Report $i',
                'status': 'SUBMITTED',
                'visibility': 'APPROVED',
                'affected': 1,
              },
        ].take(30).toList(),
      };
    }
    return {'items': [], 'counts': []};
  }
}

void main() {
  late Directory dir;
  late LocalClient client;
  setUp(() {
    dir = Directory.systemTemp.createTempSync();
    client = LocalClient(dir);
    api = client;
    hi = false;
  });
  tearDown(() {
    client.http.close(force: true);
    dir.deleteSync(recursive: true);
  });
  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  for (final hindi in [false, true]) {
    for (final width in [360.0, 800.0]) {
      testWidgets('Resident header only on Home (Hindi $hindi, width $width)', (t) async {
        t.view.physicalSize = Size(width, 820);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        hi = hindi;
        await home(t);
        void checkHeader(bool visible) {
          final expected = visible ? findsOneWidget : findsNothing;
          expect(find.byType(AppBar), expected);
          expect(find.byIcon(Icons.holiday_village_rounded), expected);
          expect(find.byIcon(Icons.notifications_outlined), expected);
          expect(find.text(hindi ? 'EN' : 'हिन्दी'), expected);
          expect(find.byTooltip(hindi ? 'खोजें' : 'Search'), expected);
        }

        checkHeader(true);
        await tap(t, hindi ? 'रजिस्टर' : 'Register');
        checkHeader(false);
        await tap(t, hindi ? 'मेरी रिपोर्ट' : 'My issues');
        checkHeader(false);
        await tap(t, hindi ? 'गाँव' : 'Village');
        checkHeader(false);
        await tap(t, hindi ? 'खोया पाया' : 'Lost & found');
        checkHeader(false);
        expect(find.byType(BackButton), findsOneWidget);
        await back(t);
        checkHeader(false);
        await tap(t, hindi ? 'होम' : 'Home');
        checkHeader(true);
        await t.pumpWidget(const SizedBox());
      });
    }

    testWidgets('Blood dashboard filters and registration (Hindi $hindi)', (t) async {
      hi = hindi;
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(home: Scaffold(body: Board('blood', false, () {}))),
      );
      await t.pumpAndSettle();
      expect(find.text(hindi ? 'अभी कोई प्रविष्टि नहीं' : 'No entries yet'), findsOneWidget);
      client.boardCounts = [
        {'name': 'A+', 'total': 4},
        {'name': 'B-', 'total': 3},
      ];
      client.boardItems = [
        for (final kind in ['need', 'donor'])
          {
            'kind': kind, 'id': kind, 'title': 'A+', 'state': 'active',
            'place': '', 'detail': '', 'offers': [], 'mine': true,
            'created': DateTime.now().toIso8601String(),
          },
      ];
      final dynamic board = t.state(find.byType(Board));
      await board.refreshVisible();
      await t.pumpAndSettle();
      expect(find.text('7'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      for (final group in groups) {
        expect(find.text(group), findsOneWidget);
      }
      await t.tap(find.text('A+'));
      await t.pumpAndSettle();
      expect(board.filter, 'donor');
      expect(board.selectedGroup, 'A+');
      await t.tap(find.text('B-'));
      await t.pumpAndSettle();
      expect(find.text(hindi ? 'सभी दिखाएँ' : 'Show all'), findsOneWidget);
      await t.tap(find.text(hindi ? 'सभी' : 'All'));
      await t.pumpAndSettle();
      expect(board.selectedGroup, isNull);
      final register = find.widgetWithText(
        FilledButton, hindi ? 'रक्तदाता बनें' : 'Become a Donor',
      );
      await t.ensureVisible(register);
      await t.tap(register);
      await t.pumpAndSettle();
      expect(t.widget<EntryForm>(find.byType(EntryForm)).kind, 'donor');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('Completed work refreshes in Village services (Hindi $hindi)', (t) async {
      hi = hindi;
      await home(t);
      await tap(t, hindi ? 'गाँव' : 'Village');
      await tap(t, hindi ? 'पूरे हुए काम' : 'Completed work');
      expect(find.text(hindi ? 'अभी कोई काम पूरा नहीं हुआ है' : 'No completed work yet'), findsOneWidget);
      client.completedWork = [
        {'id':'report:42','kind':'resolution','ref':'AG-42','village':'Village A',
         'title':'Road','detail':'Fixed','date':'2026-01-01'},
      ];
      final dynamic services = t.state(find.byType(Services).last);
      await services.refreshVisible();
      await t.pumpAndSettle();
      expect(find.textContaining('AG-42'), findsOneWidget);
      expect(find.text(hindi ? 'बदलें' : 'Edit'), findsNothing);
      client.completedWork = [];
      await services.refreshVisible();
      await t.pumpAndSettle();
      expect(find.textContaining('AG-42'), findsNothing);
    });

    testWidgets(
      'system Back unwinds form, service, menu, register and home (Hindi $hindi)',
      (t) async {
        hi = hindi;
        await home(t);
        final dynamic state = t.state(find.byType(Home));
        await tap(t, hindi ? 'रजिस्टर' : 'Register');
        await tap(t, hindi ? 'काम जारी' : 'In progress');
        await tap(t, hindi ? 'गाँव' : 'Village');
        await tap(t, hindi ? 'रक्तदाता और ज़रूरत' : 'Blood donors & requests');
        final request = find.text(hindi ? 'रक्त का अनुरोध करें' : 'Request Blood');
        await t.ensureVisible(request);
        await t.tap(request);
        await t.pumpAndSettle();
        expect(t.widget<EntryForm>(find.byType(EntryForm)).kind, 'need');
        await back(t);
        expect(find.byType(Board), findsOneWidget);
        await back(t);
        expect(find.byType(Board), findsNothing);
        expect(
          find.text(hindi ? 'रक्तदाता और ज़रूरत' : 'Blood donors & requests'),
          findsOneWidget,
        );
        await back(t);
        expect(state.tab, 3);
        expect(state.filter, 'IN_PROGRESS');
        await back(t);
        expect(state.tab, 0);
        expect(
          ModalRoute.of(t.element(find.byType(Scaffold)))!.popDisposition,
          RoutePopDisposition.bubble,
        );
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'shortcut returns to its origin and restores the feed scroll position',
    (t) async {
      client.count = 22;
      await home(t);
      final dynamic state = t.state(find.byType(Home));
      state.scroll.jumpTo(345.0);
      await t.pumpAndSettle();
      state.service('notice');
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(state.tab, 0);
      expect(state.scroll.offset, 345.0);
      state.service('blood');
      await t.pumpAndSettle();
      await back(t);
      expect(state.tab, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'voter search and services menu unwind separately on phones',
    (t) async {
      t.view.physicalSize = const Size(410, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await home(t);
      await tap(t, 'Village');
      await tap(t, 'Voter slips');
      expect(find.byType(RollLookup), findsOneWidget);
      expect(find.text('Add slip'), findsNothing);
      await back(t);
      expect(find.byType(RollLookup), findsNothing);
      await back(t);
      expect(find.text('Village feed'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dialog and search return to the same tab and release Back at root',
    (t) async {
      await home(t);
      final dynamic state = t.state(find.byType(Home));
      await t.tap(find.byIcon(Icons.search).first);
      await t.pumpAndSettle();
      await back(t);
      expect(find.byType(AlertDialog), findsNothing);
      await t.tap(find.byIcon(Icons.search).first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), 'school');
      await tap(t, 'Continue');
      expect(state.search, 'school');
      expect(find.byType(AppBar), findsNothing);
      await back(t);
      expect(state.search, isEmpty);
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
      expect(state.history, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final hindi in [false, true]) {
    testWidgets('only admin sees totals, no average (Hindi $hindi)', (t) async {
      hi = hindi;
      client.admin = 'test';
      await home(t);
      final average = find.textContaining(hindi ? 'औसत समाधान' : 'Average resolution');
      for (final value in ['1234', '123', '321', '42']) {
        expect(find.text(value), findsOneWidget);
      }
      expect(average, findsNothing);
      await t.tap(find.byIcon(Icons.logout));
      await t.pumpAndSettle();
      expect(find.text('1234'), findsNothing);
      expect(find.text(hindi ? 'देरी' : 'Overdue'), findsNothing);
      expect(average, findsNothing);
      expect(find.text('Village news'), findsOneWidget);
      expect(find.text(hindi ? 'पर्ची' : 'Voter slip'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('About works offline in Hindi and English and returns to Village', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await home(t);
    await tap(t,'Village');
    client.offline=true;
    final before=client.calls.length;
    await tap(t,'About Aapna Gaon');
    expect(find.text('Dhindha Gram Panchayat'),findsOneWidget);
    expect(find.textContaining('Rajasthan Sampark'),findsWidgets);
    expect(find.byType(AppBar), findsNothing);
    expect(client.calls.length,before);
    await back(t);
    client.offline = false;
    await tap(t, 'Home');
    await tap(t, 'हिन्दी');
    await tap(t, 'गाँव');
    client.offline = true;
    final beforeHindi = client.calls.length;
    await tap(t, 'अपना गाँव के बारे में');
    expect(find.text('ग्राम पंचायत ढींढा'),findsOneWidget);
    expect(client.calls.length, beforeHindi);
    await back(t);
    expect(find.text('गाँव की सेवाएँ'),findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('sign in lands on management and opens the complaint queue', (t) async {
    t.view.physicalSize = const Size(390, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await home(t);
    await tap(t,'Village');
    expect(find.text('Dashboard'),findsNothing);
    await tap(t,'Admin sign in');
    for(final input in find.byType(TextFormField).evaluate().toList()){
      await t.enterText(find.byWidget(input.widget),'test');
    }
    await tap(t,'Continue');
    expect(find.text('Admin dashboard'),findsOneWidget);
    await tap(t,'Review complaints');
    expect(client.calls,contains('queue'));
    await tap(t,'Dashboard');
    await tap(t,'Add slip');
    expect(find.byType(AddVoterSlip),findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('admin ward directory has no Publish and announcements still do', (t) async {
    client.admin = 'test';
    await home(t);
    final dynamic state = t.state(find.byType(Home));
    state.service('area');
    await t.pumpAndSettle();
    expect(find.text('Wards & localities'), findsOneWidget);
    expect(find.text('Publish'), findsNothing);
    await back(t);
    state.service('notice');
    await t.pumpAndSettle();
    expect(find.text('Publish'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('password change checks confirmation and returns to resident home', (t) async {
    t.view.physicalSize = const Size(390, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    client.admin = 'test';
    await home(t);
    await tap(t, 'Dashboard');
    await tap(t, 'Change password');
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    expect(fields, findsNWidgets(3));
    for (final input in t.widgetList<TextField>(fields)) {
      expect(input.obscureText, isTrue);
    }
    await t.enterText(fields.at(0), 'old test password');
    await t.enterText(fields.at(1), 'updated test password');
    await t.enterText(fields.at(2), 'wrong confirmation');
    await tap(t, 'Save password');
    expect(find.text('New passwords do not match.'), findsOneWidget);
    expect(client.calls, isNot(contains('changePassword')));
    await t.enterText(fields.at(2), 'updated test password');
    await tap(t, 'Save password');
    expect(client.admin, isNull);
    expect(find.text('Village feed'), findsOneWidget);
    expect(find.text('Change password'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('admin logout clears service and queue history', (t) async {
    client.admin = 'test';
    await home(t);
    final dynamic state = t.state(find.byType(Home));
    await tap(t, 'Dashboard');
    expect(find.text('Admin dashboard'), findsOneWidget);
    expect(find.text('Add slip'), findsOneWidget);
    await tap(t, 'Announcements');
    await t.tap(find.byIcon(Icons.logout));
    await t.pumpAndSettle();
    expect(state.history, isEmpty);
    expect(state.admin, false);
    expect(state.tab, 0);
    await t.pumpWidget(const SizedBox());
  });

  const example = {
    'description': 'School pump',
    'landmark': 'School',
    'category': 'water',
    'ward': 1,
    'key': 'saved-key',
  };
  testWidgets('expiry purges privileged routes and rejects late queue responses', (t) async {
    client.admin = 'first';
    await home(t);
    final dynamic state = t.state(find.byType(Home));
    client.pendingQueue = Completer<RowData>();
    final pending = state.load(background: true);
    showDialog<void>(
      context: t.element(find.byType(Home)),
      builder: (_) => const AlertDialog(title: Text('Staff only')),
    );
    await t.pump();
    client.endSession('first');
    client.pendingQueue!.complete({'items': [{'description': 'Staff only'}]});
    await pending;
    await t.pumpAndSettle();
    expect(state.items, isEmpty);
    expect(find.text('Staff only'), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
    expect(client.calls, contains('feed'));
    client.pendingQueue = null;
    client.admin = 'second';
    state.navigate(0);
    await t.pumpAndSettle();
    client.endSession('first');
    expect(client.admin, 'second');
    await t.tap(find.byIcon(Icons.logout));
    await t.pumpAndSettle();
    expect(client.admin, isNull);
    expect(find.byIcon(Icons.logout), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  test('personal, legacy and assisted drafts survive independently without callback data', () {
    client.save('draft', example);
    final slot = 'draft-${uuid()}';
    client.saveDraft(slot, {
      ...example,
      'caller': 'Private',
      'callback': '123',
      'ward': 2,
      'photo': 'test',
      'sharePhoto': true,
    }, true);
    client.saveDraft('assistedDraft-${uuid()}', example, false);
    final restored = Client(dir);
    expect(restored.drafts(false), hasLength(2));
    expect(restored.drafts(true), hasLength(1));
    expect(restored.read(slot), {
      ...example,
      'ward': 2,
      'photo': 'test',
      'sharePhoto': true,
      'queued': true,
    });
    restored.removeDraft(slot);
    expect(restored.read('draft'), example);
    restored.http.close();
  });
  test('history keeps references, legacy strings and read state across language switches', () {
    final alert = {
      'ref': 'AG-42',
      'event': 'MERGE',
      'category': 'water',
      'read': true,
    };
    client.save('alerts', {
      'items': ['Legacy', ...List.filled(60, alert)],
    });
    final history = restoreAlerts(client.read('alerts')['items']);
    expect(history.length, 50);
    expect(alertLabel(history.first), 'Legacy');
    for (final lang in [true, false, true]) {
      hi = lang;
      expect(
        alertLabel(history.last),
        lang ? 'AG-42 · पानी · शिकायतें जोड़ी गईं' : 'AG-42 · Water · Merged',
      );
      expect(history.last['read'], true);
    }
  });
  test('only complete snapshots prune stale notifications', () {
    final live = {
      'ref': 'AG-1',
      'event': 'UPDATE',
      'ticket': 'one',
      'version': 2,
      'read': true,
    };
    final saved = [
      live,
      {...live, 'version': 1},
      {'ref': 'AG-2'},
      {'ref': 'blood', 'ticket': 'gone'},
    ];
    expect(currentAlerts(saved, {}), saved);
    expect(
      currentAlerts(saved, {
        'activity': [live],
        'offerUpdates': [],
      }),
      [live],
    );
    expect(currentAlerts(saved, {'activity': [], 'offerUpdates': []}), isEmpty);
  });

  testWidgets(
    'phone drawer preserves the underlying tab and individual read state',
    (t) async {
      t.view.physicalSize = const Size(360, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      client.save('alerts', {
        'items': ['First update', 'Second update'],
      });
      await home(t);
      await tap(t, 'Register');
      final dynamic state = t.state(find.byType(Home));
      Future<void> open() async {
        expect(find.byIcon(Icons.notifications_outlined), findsNothing);
        await t.dragFrom(const Offset(358, 300), const Offset(-320, 0));
        await t.pumpAndSettle();
        expect(t.getRect(find.byType(Drawer)).right, 360);
      }

      await open();
      await tap(t, 'First update');
      expect(find.byTooltip('Unread · Mark as read'), findsOneWidget);
      expect(client.read('alerts')['items'].last['read'], false);
      await back(t);
      expect(state.tab, 3);
      expect(find.byType(Drawer), findsNothing);
      await open();
      await t.drag(find.byType(Drawer), const Offset(310, 0));
      await t.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      await open();
      await tap(t, 'Mark all read');
      expect(state.alerts.any(state.unread), false);
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(state.tab, 3);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'bell keeps read updates, handles expired blood requests and clears history',
    (t) async {
      final entry = {
        'ref': 'AG-9',
        'category': 'water',
        'event': 'APPROVE',
        'read': false,
      };
      client.save('alerts', {
        'items': [entry],
      });
      await home(t);
      final dynamic state = t.state(find.byType(Home));
      final blood = {
        'id': 'a',
        'created': '2026-01-01T10:00:00Z',
        'title': 'A+',
        'expires': '2099-01-01T10:00:00Z',
      };
      state.syncBlood({
        'bloodRequests': [blood],
      });
      state.syncBlood({
        'bloodRequests': [blood],
      });
      expect(state.alerts.length, 2);
      state.syncBlood({
        'bloodRequests': [
          {...blood, 'expires': '2020-01-01T10:00:00Z'},
        ],
      });
      expect(state.alerts.length, 1);
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.notifications_outlined));
      await t.pumpAndSettle();
      expect(find.textContaining('No longer listed'), findsNothing);
      expect(find.text('AG-9 · Water · Approved'), findsOneWidget);
      expect(find.byType(Drawer), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(t.getRect(find.byType(Drawer)).right, 800);
      expect(find.byTooltip('Unread · Mark as read'), findsOneWidget);
      await back(t);
      expect(client.read('alerts')['items'].last['read'], false);
      await t.tap(find.byIcon(Icons.notifications_outlined));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Unread · Mark as read'));
      await t.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('All caught up'), findsNothing);
      expect(find.byTooltip('Unread · Mark as read'), findsNothing);
      expect(client.read('alerts')['items'].last['read'], true);
      await t.pumpWidget(const SizedBox());
      hi = true;
      await home(t);
      await t.tap(find.byIcon(Icons.notifications_outlined));
      await t.pumpAndSettle();
      expect(find.text('AG-9 · पानी · मंज़ूर हुई'), findsOneWidget);
      await tap(t, 'इतिहास हटाएँ');
      await tap(t, 'रद्द करें');
      expect(client.read('alerts')['items'], hasLength(1));
      await tap(t, 'इतिहास हटाएँ');
      await tap(t, 'हटाएँ');
      expect(find.text('कोई सूचना नहीं'), findsOneWidget);
      expect(find.text('सूचनाएँ'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      expect(find.text('सभी सूचनाएँ पढ़ ली हैं'), findsNothing);
      expect(client.read('alerts')['items'], isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final hindi in [false, true]) {
    testWidgets('New report opens a clean form, keeps original draft (Hindi $hindi)', (
      t,
    ) async {
      hi = hindi;
      client.save('draft', {
        ...example,
        'photo': 'unrelated',
        'sharePhoto': true,
      });
      await t.pumpWidget(
        MaterialApp(
          home: Report(
            wards,
            ['water', 'roads'],
            false,
            'draft-${uuid()}',
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('School pump'), findsNothing);
      expect(find.text('Village A'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      await t.enterText(find.byType(TextField).first, 'New report');
      expect(client.read('draft')['photo'], 'unrelated');
      expect(client.drafts(false), hasLength(2));
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      'register preserves filters in both directions (Hindi $hindi)',
      (t) async {
        hi = hindi;
        await home(t);
        await tap(t, hindi ? 'रजिस्टर' : 'Register');
        await tap(t, hindi ? 'सभी गाँव' : 'All villages');
        await tap(t, 'Village B');
        await tap(t, hindi ? 'काम जारी' : 'In progress');
        for (final mine in [true, false]) {
          await t.tap(find.byType(FilterChip));
          await t.pumpAndSettle();
          expect(client.lastFeed['stage'], 'IN_PROGRESS');
          expect(client.lastFeed['ward'], 2);
          expect(client.lastFeed['mine'], mine);
        }
        await tap(t, hindi ? 'फ़िल्टर (2)' : 'Filters (2)');
        final photos = find.widgetWithText(ListTile, hindi ? 'पहले और बाद' : 'Before & after');
        await t.ensureVisible(photos);
        await t.tap(photos);
        await t.pumpAndSettle();
        expect(client.lastFeed['stage'], 'photos');
        expect(client.lastFeed['ward'], 2);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'queued report requires confirmation and reuses its key after a lost response',
    (t) async {
      t.view.physicalSize = const Size(900, 1700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      client.saveDraft('draft', example, true);
      await t.pumpWidget(
        const MaterialApp(home: Report(wards, ['water'], false, 'draft')),
      );
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(client.files, isEmpty);
      await tap(t, 'Review and send');
      await tap(t, 'Cancel');
      expect(client.files, isEmpty);
      await tap(t, 'Review and send');
      await tap(t, 'Submit report');
      expect(client.read('draft')['queued'], true);
      await tap(t, 'Review and send');
      await tap(t, 'Submit report');
      expect(client.files.map((f) => f['key']), ['saved-key', 'saved-key']);
      expect(client.read('draft'), isEmpty);
      expect(
        client.calls.where((a) => a == 'match').length,
        greaterThanOrEqualTo(3),
      );
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('callback retry recovers a committed report after restart', (t) async {
    t.view.physicalSize = const Size(900, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    client.saveDraft('draft', example, false);
    const form = MaterialApp(home: Report(wards, ['water'], false, 'draft'));
    await t.pumpWidget(form);
    await t.pump(const Duration(seconds: 1));
    await tap(t, 'Private callback · optional');
    await t.enterText(find.widgetWithText(TextField, 'Mobile for admin only'), '9999999999');
    await tap(t, 'Submit report');
    final draft = client.read('draft');
    expect(draft['pendingKey'], client.files.single['key']);
    expect(draft.containsKey('callback'), isFalse);
    expect(draft.containsKey('caller'), isFalse);
    await t.pumpWidget(const SizedBox());
    client.recovered = true;
    await t.pumpWidget(form);
    await t.pump(const Duration(seconds: 1));
    await tap(t, 'Submit report');
    expect(client.files, hasLength(1));
    expect(find.text('Report received'), findsOneWidget);
    expect(client.read('draft'), isEmpty);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'background refresh preserves a second page through failure and recovery',
    (t) async {
      client.count = 31;
      await home(t);
      final dynamic state = t.state(find.byType(Home));
      expect(state.items.length, 30);
      await state.load(append: true);
      await t.pump();
      expect(state.items.length, 31);
      expect(client.lastFeed['exclude'].length, 30);
      state.scroll.jumpTo(280.0);
      client.offline = true;
      await state.load(background: true);
      await t.pump();
      expect(state.items.length, 31);
      client.offline = false;
      client.count = 32;
      await t.pump(const Duration(seconds: 61));
      await t.pumpAndSettle();
      expect(find.text('Show updates'), findsOneWidget);
      expect(state.scroll.offset, 280.0);
      await tap(t, 'Show updates');
      await state.load(append: true);
      await t.pump();
      expect(state.items.map((x) => x['ticket']).toSet().length, 32);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'repair picker cancellation preserves consent, replacement resets it',
    (t) async {
      final image = File('server/fixtures/fixture.jpg').readAsBytesSync();
      final picks = <Uint8List?>[null, image, null, image];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        device,
        (call) async => picks.removeAt(0),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () =>
                  fields(c, 'Repair', {'note': 'Note'}, photo: true),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tap(t, 'Open');
      const pick = 'Add required repair photo';
      await tap(t, pick);
      expect(find.byType(Image), findsNothing);
      await tap(t, pick);
      await tap(t, 'Reviewed for public display');
      await tap(t, pick);
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        true,
      );
      await tap(t, pick);
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        false,
      );
    },
  );
}

Future<void> home(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    device,
    (call) async => null,
  );
  await tester.pumpWidget(const MaterialApp(home: Home()));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}
