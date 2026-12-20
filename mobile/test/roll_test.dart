import 'dart:io';

import 'package:aapna_gaon/main.dart';
import 'package:aapna_gaon/client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class RollClient extends Client {
  RollClient() : super(Directory.systemTemp);
  final requests = <RowData>[];
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    expect(action, 'electoral');
    requests.add(fields);
    if (fields['mode'] == 'suggest')
      return {
        'items': [
          {'label': 'दीपा शर्मा', 'ward': 1, 'token': 'fixture'},
        ],
      };
    return {
      'matched': true,
      'ward': 1,
      'serial': 7,
      'details': {
        'epic': 'TEST-42',
        'relation': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        'age': 36,
      },
      'image': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    };
  }
}

void main() {
  testWidgets('residents can open ward maps without individual lookup', (
    tester,
  ) async {
    hi = false;
    final client = RollClient();
    api = client;
    addTearDown(() => client.http.close(force: true));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RollLookup())));
    expect(find.byType(TextField), findsWidgets);
    expect(find.textContaining('Rajasthan SEC'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(find.text('Print'), findsNothing);
    await tester.ensureVisible(find.text('Ward 1'));
    await tester.tap(find.text('Ward 1'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(client.requests, isEmpty);
  });

  testWidgets('name-only search debounces and opens polling details', (
    t,
  ) async {
    hi = false;
    final client = RollClient();
    api = client;
    addTearDown(() => client.http.close(force: true));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: RollLookup())));
    await t.enterText(find.byType(TextField).first, 'D');
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byType(TextField).first, 'Dee');
    await t.pump(const Duration(milliseconds: 100));
    await t.enterText(find.byType(TextField).first, 'Deepa');
    expect(client.requests, isEmpty);
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(client.requests.single, {'mode': 'suggest', 'name': 'Deepa'});
    await t.tap(find.text('दीपा शर्मा'));
    await t.pumpAndSettle();
    expect(client.requests.last, {'mode': 'open', 'token': 'fixture'});
    expect(find.textContaining('Room 13'), findsNothing);
    expect(find.text('Unofficial slip'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.textContaining('Age'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SlipLayout),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(find.text('Add or edit details'), findsNothing);
    expect(find.textContaining('TEST-42'), findsOneWidget);
    expect(client.requests.length, 2);
  });
}
