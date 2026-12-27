import 'dart:async';
import 'dart:io';

import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, wards, tap, home;

class ReviewClient extends LocalClient {
  ReviewClient(super.directory);
  Completer<RowData>? pending;
  String? supported;
  bool useBoardFixtures = false;

  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    if (action == 'file' && pending != null) return pending!.future;
    final result = await super.call(action, fields);
    if (action == 'support') supported = fields['ticket'];
    if (action == 'match') {
      return {
        'items': [
          {
            'ticket': 'internal',
            'ref': 'AG-67',
            'description': 'School tap',
            'affected': 2,
          },
        ],
      };
    }
    if (action == 'board' && !useBoardFixtures) {
      return {
        'counts': [],
        'items': [
          {
            'id': 'demo',
            'kind': 'lost',
            'place': '',
            'detail': '',
            'title': 'Bag',
            'created': '2026-01-01T00:00:00Z',
          },
        ],
      };
    }
    return result;
  }
}

void main() {
  late ReviewClient client;
  setUp(() {
    client = ReviewClient(Directory.systemTemp.createTempSync());
    api = client;
    hi = false;
  });
  tearDown(() {
    client.http.close(force: true);
    client.directory.deleteSync(recursive: true);
  });

  Future<void> form(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Report(wards, ['water'], false, 'draft')),
    );
    await tester.pumpAndSettle();
  }

  for (final keep in [true, false]) {
    testWidgets('support uses the public reference and respects keep=$keep', (
      tester,
    ) async {
      client.saveDraft('draft-other', {'description': 'Other'}, false);
      await form(tester);
      await tester.enterText(find.byType(TextField).first, 'Tap broken');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tap(tester, 'I have the same issue');
      await tap(tester, 'Cancel');
      expect(client.supported, isNull);
      expect(client.read('draft')['description'], 'Tap broken');
      await tap(tester, 'I have the same issue');
      await tap(
        tester,
        keep ? 'Support and keep draft' : 'Support and discard draft',
      );
      expect(client.supported, 'internal');
      expect(client.read('draft').isNotEmpty, keep);
      expect(client.read('draft-other')['description'], 'Other');
      final receipt = tester.widget<SelectableText>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(SelectableText),
        ),
      );
      expect(receipt.data, startsWith('AG-67'));
      expect(receipt.data, isNot(contains('internal')));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('missing fields, match retry and progress', (tester) async {
    await form(tester);
    await tap(tester, 'Submit report');
    expect(find.text('Describe the problem'), findsOneWidget);
    expect(find.text('Enter a nearby landmark'), findsOneWidget);
    client.offline = true;
    await tester.enterText(find.byType(TextField).first, 'Tap broken');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Could not check for similar reports.'), findsOneWidget);
    client.offline = false;
    await tap(tester, 'Retry');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('School tap'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'School');
    await tester.pump(const Duration(seconds: 1));
    client.pending = Completer<RowData>();
    await tester.ensureVisible(find.text('Submit report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit report'));
    await tester.pump();
    expect(find.text('Submitting report…'), findsOneWidget);
    client.pending!.complete({'ref': 'AG-1'});
    await tester.pumpAndSettle();
    expect(find.text('Report received'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offline board does not imply zero donors', (tester) async {
    client.offline = true;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Board('blood', false, () {}))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load the board.'), findsOneWidget);
    expect(find.byType(Chip), findsNothing);
    expect(find.text('No entries yet'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final hindi in [false, true]) {
    testWidgets('Lost and found board and both actions (Hindi $hindi)', (tester) async {
      hi = hindi;
      client.useBoardFixtures = true;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Board('lost', false, () {}))),
      );
      await tester.pumpAndSettle();
      expect(find.text(hindi ? 'अभी कोई वस्तु नहीं है' : 'No items yet'), findsOneWidget);
      expect(find.text('0'), findsNWidgets(2));
      final dynamic board = tester.state(find.byType(Board));
      client.boardItems = [
        for (final kind in ['lost', 'found'])
          {
            'id': kind, 'kind': kind, 'place': 'School', 'detail': '',
            'title': kind == 'lost' ? 'Wallet' : 'Keys',
            'created': DateTime.now().toIso8601String(), 'phone': 'private',
          },
      ];
      await board.refreshVisible();
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNWidgets(2));
      expect(find.text('private'), findsNothing);
      for (final kind in ['lost', 'found']) {
        final label = kind == 'lost'
            ? (hindi ? 'खोया' : 'Lost')
            : (hindi ? 'मिला' : 'Found');
        await tester.tap(find.widgetWithText(TextButton, label));
        await tester.pumpAndSettle();
        expect(board.filter, kind);
        if (!hindi) {
          expect(find.text('Wallet'), kind == 'lost' ? findsOneWidget : findsNothing);
          expect(find.text('Keys'), kind == 'found' ? findsOneWidget : findsNothing);
        }
        await tester.tap(find.widgetWithText(FilledButton, label));
        await tester.pumpAndSettle();
        expect(tester.widget<EntryForm>(find.byType(EntryForm)).kind, kind);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('empty filtered board offers a return to all', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Board('lost', false, () {}))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Found'));
    await tester.pumpAndSettle();
    await tap(tester, 'Show all');
    expect(find.textContaining('Bag'), findsOneWidget);
  });

  testWidgets('invalid search stays in the dialog', (tester) async {
    await home(tester);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'a' * 121);
    await tap(tester, 'Continue');
    expect(find.text('Use at most 120 characters'), findsOneWidget);
    expect(find.textContaining('Offline'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('switching language updates Material and keeps navigation', (
    tester,
  ) async {
    await home(tester);
    await tester.pumpWidget(const SizedBox());
    appLocale.value = const Locale('en');
    await tester.pumpWidget(const VillageApp());
    await tester.pumpAndSettle();
    await tap(tester, 'My issues');
    expect(find.byTooltip('Report a problem'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    await tap(tester, 'Home');
    await tap(tester, 'हिन्दी');
    await tap(tester, 'मेरी रिपोर्ट');
    expect(find.byTooltip('समस्या दर्ज करें'), findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(find.byType(Home))).languageCode,
      'hi',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('service failure remains visible until a successful retry', (
    tester,
  ) async {
    client.offline = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Services(
            false,
            () {},
            initial: 'notice',
            onSelect: (_) {},
            back: () {},
            openWard: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No entries yet'), findsNothing);
    expect(find.text('Could not load this service.'), findsOneWidget);
    client.offline = false;
    await tap(tester, 'Retry');
    expect(find.text('No entries yet'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  for (final hindi in [true, false]) {
    testWidgets('large text shortcuts and feed at 320dp Hindi=$hindi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      client.count = 2;
      hi = hindi;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: const Home(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ServiceIcon), findsNWidgets(5));
      expect(find.text('Report 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
