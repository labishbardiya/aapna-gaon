import 'dart:io';

import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, home;

class RequestsClient extends LocalClient {
  RequestsClient(super.directory);
  List requests = [];
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    if (action == 'feed' && fields['activity'] != true) {
      calls.add(action);
      return {'items': [], 'bloodRequests': requests};
    }
    return super.call(action, fields);
  }
}

void main() {
  testWidgets(
    'active requests appear above shortcuts and report action; empty state has no card',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync();
      final client = RequestsClient(dir);
      api = client;
      hi = false;
      addTearDown(() {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        client.http.close(force: true);
        dir.deleteSync(recursive: true);
      });
      await home(tester);
      client.requests = [
        {
          'id': 'one',
          'title': 'A+',
          'created': DateTime.now().toIso8601String(),
        },
        {
          'id': 'two',
          'title': 'O-',
          'created': DateTime.now().toIso8601String(),
        },
      ];
      final dynamic state = tester.state(find.byType(Home));
      state.syncBlood({'bloodRequests': client.requests});
      await tester.pumpAndSettle();
      final a = tester.getTopLeft(find.text('A+ blood needed').first).dy;
      final o = tester.getTopLeft(find.text('O- blood needed').first).dy;
      final donors = tester.getTopLeft(find.text('Donors').first).dy;
      expect(a, lessThan(donors));
      expect(o, lessThan(donors));
      expect(find.byIcon(Icons.bloodtype), findsNWidgets(2));
      client.requests = [];
      state.syncBlood({'bloodRequests': []});
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bloodtype), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
