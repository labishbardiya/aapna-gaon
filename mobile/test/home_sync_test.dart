import 'dart:io';

import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, home, wards;

class SnapshotClient extends LocalClient {
  SnapshotClient(super.directory);
  String? title = 'Public notice';

  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    if (action != 'feed' || fields['home'] != true)
      return super.call(action, fields);
    calls.add(action);
    return {
      'items': [],
      'home': {
        'init': {
          'wards': wards,
          'categories': ['water'],
        },
        'notice': title == null ? null : {'title': title, 'detail': 'Hours'},
      },
      'bloodRequests': [],
      'activity': [
        {
          'ticket': 'private-1',
          'event': 'REPORT_CREATED',
          'version': 1,
          'topic': 'topic-1',
        },
      ],
      'offerUpdates': [],
    };
  }
}

void main() {
  testWidgets(
    'one call opens Home and one per refresh including notice withdrawal',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync();
      final client = SnapshotClient(dir);
      api = client;
      hi = false;
      addTearDown(() {
        client.http.close(force: true);
        dir.deleteSync(recursive: true);
      });
      await home(tester);
      expect(client.calls, ['feed']);
      expect(client.read('init')['wards'], wards);
      expect(client.read('feed').keys, ['items']);
      expect(find.text('Public notice'), findsOneWidget);
      client.title = 'Changed hours';
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('Changed hours'), findsOneWidget);
      client.title = null;
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(client.calls, ['feed', 'feed', 'feed']);
      expect(find.text('Changed hours'), findsNothing);
      expect(client.read('summary')['notice'], isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
