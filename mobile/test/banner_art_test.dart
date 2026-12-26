import 'package:aapna_gaon/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final hindi in [false, true]) {
    testWidgets('Home banner in ${hindi ? "Hindi" : "English"}', (tester) async {
      app.hi = hindi;
      var tapped = false;
      Future<void> showBanner(bool admin) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: app.BannerArt(admin: admin, onTap: () => tapped = true),
            ),
          ),
        ),
      );

      await showBanner(false);
      expect(
        find.text(hindi ? 'ग्राम पंचायत ढीण्ढा' : 'Gram Panchayat Dhindha'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(hindi ? 'शिकायत दर्ज करें' : 'Report a problem'));
      expect(tapped, isTrue);

      await showBanner(true);
      expect(find.text(hindi ? 'पंचायत डेस्क' : 'Panchayat desk'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
