import 'dart:io';

import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, home;

void main() {
  testWidgets(
    'ward directory displays nine supplied maps and labels their limits',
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
      state.service('area');
      await tester.pumpAndSettle();
      expect(find.text('Ward 1'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ward 9'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Ward 9'), findsOneWidget);
      await tester.drag(find.byType(Scrollable).last, const Offset(0, 500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ward 1').last);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(
        find.textContaining('not a surveyed or GPS boundary'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
