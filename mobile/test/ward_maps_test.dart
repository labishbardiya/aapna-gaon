import 'dart:io';

import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, home;

void main() {
  test('village picker follows the ward spelling in Hindi', () {
    for (final name in ['Kanderiyan Ki Dhani', 'Kanderiyon Ki Dhani']) {
      hi = true;
      expect(village(name), 'कण्डेरियों की ढाणी');
      hi = false;
      expect(village(name), name);
    }
  });
  test('ward summary totals and bilingual search', () {
    expect(wardDirectory.map((w) => w['id']), List.generate(9, (i) => i + 1));
    expect(
      wardDirectory.fold<int>(0, (sum, w) => sum + (w['total'] as int)),
      2611,
    );
    for (final w in wardDirectory) {
      expect(w['male'] + w['female'] + w['other'], w['total']);
    }
    for (final q in ['१', 'रेलवे', 'railway']) {
      expect(matchesWard(wardDirectory.first, q), isTrue);
    }
    expect(matchesWard(wardDirectory.first, '३५'), isFalse);
    expect(matchesWard(wardDirectory.first, 'unknown'), isFalse);
  });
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
      await tester.enterText(find.byType(TextFormField), '९');
      await tester.pumpAndSettle();
      expect(find.text('Ward 9'), findsOneWidget);
      expect(find.text('Ward 1'), findsNothing);
      await tester.enterText(find.byType(TextFormField), 'रेलवे');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ward 1').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Polling booth'), findsNothing);
      expect(find.textContaining('Room 13'), findsOneWidget);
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
