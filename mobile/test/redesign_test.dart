import 'dart:io';

import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workflows_test.dart' show LocalClient, home, tap;

class VillageClient extends LocalClient {
  VillageClient(super.directory);
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    final result = await super.call(
      action,
      action == 'feed' ? {...fields, 'activity': false} : fields,
    );
    if (action == 'match') {
      return {
        'items': [
          {
            'ticket': 'old',
            'description': 'Broken tap',
            'affected': 4,
            'status': 'SUBMITTED',
            'visibility': 'APPROVED',
          },
        ],
      };
    }
    if (action == 'feed' && fields['mine'] == true) {
      for (final row in result['items']) {
        row['mine'] = row['ticket'] == 't2';
        row['supported'] = row['ticket'] == 't1';
      }
    }
    return result;
  }
}

void main() {
  for (final width in [320.0, 768.0, 1024.0]) {
    for (final hindi in [true, false]) {
      testWidgets('Village tasks at $width dp Hindi=$hindi', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final dir = Directory.systemTemp.createTempSync();
        final client = VillageClient(dir)..count = 2;
        api = client;
        hi = hindi;
        addTearDown(() {
          client.http.close(force: true);
          dir.deleteSync(recursive: true);
        });
        await home(tester);
        expect(find.text('Village news'), findsOneWidget);
        expect(
          find.text(t('Same issue', 'मेरी भी यही समस्या है')),
          findsWidgets,
        );
        await tap(tester, t('My issues', 'मेरी रिपोर्ट'));
        expect(
          find.textContaining(t('Reported by you', 'आपकी शिकायत')),
          findsOneWidget,
        );
        expect(
          find.textContaining(t('Supported by you', 'आपका समर्थन')),
          findsOneWidget,
        );
        await tap(tester, t('Village', 'गाँव'));
        expect(find.byType(ServiceIcon), findsNWidgets(11));
        expect(find.text(t('Completed work', 'पूरे हुए काम')), findsOneWidget);
        expect(find.byIcon(Icons.qr_code), findsNothing);
        await tap(tester, t('Report', 'शिकायत'));
        expect(find.byType(Report), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, 'Broken tap');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        final same = find.text(
          t('I have the same issue', 'मेरी भी यही समस्या है'),
        );
        expect(same, findsOneWidget);
        expect(
          tester.getTopLeft(same).dy,
          lessThan(tester.getTopLeft(find.text(t('Category', 'श्रेणी'))).dy),
        );
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
