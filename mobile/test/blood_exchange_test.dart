import 'dart:io';

import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class ExchangeClient extends Client {
  ExchangeClient(super.directory);
  final offers = [];
  final writes = <RowData>[];
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    if (action == 'board')
      return {
        'counts': [],
        'items': [
          {
            'id': 'request',
            'kind': 'need',
            'title': 'A+',
            'place': '',
            'detail': '',
            'mine': false,
            'created': DateTime.now().toIso8601String(),
            'offers': offers,
          },
        ],
      };
    writes.add({'action': action, ...fields});
    if (action == 'offerBlood')
      offers.add({'id': 'offer', 'accepted': false, 'shared': false});
    if (action == 'matchContact') return {'phone': '9999999999'};
    return {};
  }
}

void main() {
  testWidgets('donation needs consent and contact is fetched only on demand', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    final client = ExchangeClient(dir);
    api = client;
    hi = false;
    addTearDown(() {
      client.http.close(force: true);
      dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Board('blood', false, () {}))),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      // The request card can start below the dashboard on short screens.
      if (text == 'I can donate' || text == 'View phone number') {
        await tester.scrollUntilVisible(
          find.text(text), 160, scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('I can donate');
    await tap('Cancel');
    expect(client.writes, isEmpty);
    await tap('I can donate');
    await tap('I agree');
    expect(client.writes, isEmpty);
    await tester.enterText(find.byType(TextFormField), '8888888888');
    await tap('I agree');
    expect(client.writes.single, {
      'action': 'offerBlood',
      'phone': '8888888888',
      'consent': true,
      'id': 'request',
    });
    expect(find.text('View phone number'), findsNothing);
    client.offers.single['shared'] = true;
    final dynamic state = tester.state(find.byType(Board));
    await state.refreshVisible();
    await tester.pumpAndSettle();
    expect(find.text('9999999999'), findsNothing);
    await tap('View phone number');
    expect(client.writes.last, {
      'action': 'matchContact',
      'id': 'request',
      'offer': 'offer',
    });
    expect(find.text('9999999999'), findsOneWidget);
    await tap('Close');
    expect(find.text('9999999999'), findsNothing);
  });
}
