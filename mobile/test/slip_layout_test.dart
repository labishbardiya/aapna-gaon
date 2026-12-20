import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('English slip keeps the original name and exact identifiers', (
    tester,
  ) async {
    hi = false;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SlipLayout(
            name: 'दीपा शर्मा',
            ward: 1,
            serial: 3,
            details: {
              'relationship': 'father',
              'relationText': 'राम',
              'sexText': 'F',
              'houseText': '0012',
              'epicText': 'TEST/01/0001',
            },
          ),
        ),
      ),
    );
    for (final text in [
      'Deepa Sharma (दीपा शर्मा)',
      'Father',
      'Ram (राम)',
      'Female',
      '0012',
      'TEST/01/0001',
    ]) {
      expect(find.textContaining(text), findsOneWidget);
    }
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('Hindi slip omits age and wraps on narrow displays', (t) async {
    hi = true;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => hi = false);
    for (final width in [540.0, 260.0, 210.0]) {
      t.view.physicalSize = Size(width + 60, 800);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: width,
                child: const SlipLayout(
                  name: 'दीपा शर्मा',
                  ward: 1,
                  serial: 7,
                  details: {
                    'house': '11',
                    'epic': 'TEST-42',
                    'age': 36,
                    'sex': 'F',
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.textContaining('दीपा शर्मा'), findsOneWidget);
      expect(find.textContaining('महिला'), findsOneWidget);
      expect(find.textContaining('आयु'), findsNothing);
      if (width >= 250) {
        final a = t.getTopLeft(find.textContaining('क्रमांक'));
        final b = t.getTopLeft(find.textContaining('ग्राम'));
        expect(a.dy, b.dy);
        expect(a.dx, lessThan(b.dx));
      }
    }
  });
}
