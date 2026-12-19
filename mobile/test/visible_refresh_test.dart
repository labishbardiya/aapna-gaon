import 'dart:io';

import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, home;

void main() {
  testWidgets(
    'refresh only the visible board and suspend polling while paused',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync();
      final client = LocalClient(dir);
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
      final dynamic state = tester.state(find.byType(Home));
      state.service('notice');
      await tester.pumpAndSettle();
      expect(client.calls, contains('village'));
      state.service('blood');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(client.calls, contains('board'));
      client.calls.clear();
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(client.calls.where((c) => c == 'board').length, 1);
      expect(client.calls, isNot(contains('village')));
      client.calls.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 3));
      expect(client.calls, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(client.calls.where((c) => c == 'board').length, 1);
      expect(client.calls, isNot(contains('village')));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
