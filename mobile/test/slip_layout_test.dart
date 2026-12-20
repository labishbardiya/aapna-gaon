import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Hindi slip pairs four rows and wraps on narrow displays', (
    t,
  ) async {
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
                    'relative': 'मोहन',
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
      expect(find.textContaining('36 / महिला'), findsOneWidget);
      if (width >= 250) {
        final a = t.getTopLeft(find.textContaining('क्रमांक'));
        final b = t.getTopLeft(find.textContaining('ग्राम'));
        expect(a.dy, b.dy);
        expect(a.dx, lessThan(b.dx));
      }
    }
  });
}
