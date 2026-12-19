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
    if (fields['kind'] == 'house') return {'matched': false, 'ambiguous': true};
    return {
      'matched': true,
      'serial': 7,
      'image': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    };
  }
}

void main() {
  testWidgets(
    'roll search validates, handles ambiguous matches and shows polling details',
    (t) async {
      hi = false;
      final client = RollClient();
      api = client;
      addTearDown(() => client.http.close(force: true));
      await t.pumpWidget(MaterialApp(home: Scaffold(body: RollLookup())));
      await t.tap(find.text('Search roll'));
      await t.pumpAndSettle();
      expect(client.requests, isEmpty);
      await t.enterText(find.byType(TextFormField).first, 'Deepa Sharma');
      await t.tap(find.byType(DropdownButtonFormField<int>));
      await t.pumpAndSettle();
      await t.tap(find.text('1').last);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).last, '१२');
      await t.tap(find.text('Search roll'));
      await t.pumpAndSettle();
      expect(client.requests.single['number'], 12);
      expect(find.textContaining('Several matches'), findsOneWidget);
      await t.ensureVisible(find.text('Roll serial'));
      await t.tap(find.text('Roll serial'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).last, '7');
      await t.tap(find.text('Search roll'));
      await t.pumpAndSettle();
      expect(find.textContaining('Room 13'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    },
  );
}
