import 'dart:convert';
import 'dart:io';
import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'workflows_test.dart' show LocalClient, tap, wards;

void main() {
  for (final hindi in [false, true]) {
    for (final empty in [false, true]) {
      testWidgets('discard confirmation Hindi=$hindi empty=$empty', (tester) async {
        tester.view.physicalSize = const Size(960, 2600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final directory = Directory.systemTemp.createTempSync();
        final client = LocalClient(directory);
        api = client;
        hi = hindi;
        addTearDown(() {
          client.http.close(force: true);
          directory.deleteSync(recursive: true);
        });
        final slot = 'draft-${uuid()}';
        client.saveDraft('draft', {'description':'Other report'}, false);
        if (!empty) {
          client.saveDraft(slot, {
            'ward':1, 'category':'water', 'key':uuid(),
            'description':'School pump', 'landmark':'Gate',
            'photo':base64Encode(File('server/fixtures/fixture.jpg').readAsBytesSync()),
            'sharePhoto':true,
          },false);
        }
        final original = client.read(slot);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push<void>(context, MaterialPageRoute<void>(
              builder: (_) => Report(wards, const ['water'], false, null, slot),
            )),
            child: const Text('Open'),
          ),
        ))));
        await tap(tester, 'Open');
        await tester.pump(const Duration(seconds:1));
        final discard = hindi ? 'ड्राफ़्ट हटाएँ' : 'Discard draft';
        await tap(tester, discard);
        expect(find.text(hindi ? 'ड्राफ़्ट हटाएँ?' : 'Discard draft?'), findsOneWidget);
        await tap(tester, hindi ? 'रद्द करें' : 'Cancel');
        expect(find.byType(Report),findsOneWidget);
        expect(client.read(slot),original);
        if (!empty) {
          final dynamic state = tester.state(find.byType(Report));
          expect(state.image, original['photo']);
          expect(state.consent,true);
        }
        await tap(tester, discard);
        await tap(tester, hindi ? 'हटाएँ' : 'Discard');
        expect(find.text('Open'),findsOneWidget);
        expect(client.file(slot).existsSync(),false);
        expect(client.read('draft')['description'],'Other report');
        expect(client.files,isEmpty);
      });
    }
  }
}
