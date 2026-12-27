import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Keep real socket callbacks outside the widget test's simulated clock.
class Loopback extends HttpOverrides {}

class TestInstallation extends Client {
  final zone = Zone.current;
  TestInstallation(super.directory);

  @override
  Future<RowData> call(String action, [RowData fields = const {}]) {
    final result = Completer<RowData>();
    zone.run(() async {
      try {
        result.complete(await super.call(action, fields));
      } catch (e, stack) {
        if (action == 'inspectImage') print('Admin image request failed: $e');
        result.completeError(e, stack);
      }
    });
    return result.future;
  }
}

void main() {
  for (final hindi in [false, true]) {
    for (final lost in [true, false]) {
      final kind = lost ? 'lost' : 'found';
      testWidgets('$kind ${hindi ? "Hindi" : "English"} photo to approved listing', (tester) async {
        expect(endpoint, 'http://127.0.0.1:3280/v1');
        expect(Platform.environment['PGDATABASE'], 'gaon_mobile_test');
        final root = Platform.environment['PGHOST']!;
        expect(root, startsWith('/tmp/gaon.'));
        hi = hindi;
        tester.view.physicalSize = const Size(390, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final clients = <Client>[];
        await tester.runAsync(() async {
          HttpOverrides.runWithHttpOverrides(() {
            for (var i = 0; i < 3; i++) {
              clients.add(TestInstallation(Directory.systemTemp.createTempSync()));
            }
          }, Loopback());
        });
        final owner = clients[0], admin = clients[1], visitor = clients[2];
        final picker = tester.binding.defaultBinaryMessenger;
        final photo = File('$root/item.png').readAsBytesSync();
        final source = lost ? 'camera' : 'photo';
        var picks = 0;
        picker.setMockMethodCallHandler(device, (call) async {
          if (call.method == source) {
            picks++;
            return photo;
          }
          return null;
        });
        addTearDown(() {
          picker.setMockMethodCallHandler(device, null);
          for (final c in clients) {
            c.http.close(force: true);
            c.directory.deleteSync(recursive: true);
          }
        });

        Future<void> waitFor(bool Function() ready, String step) async {
          for (var i = 0; i < 160; i++) {
            await tester.pump(const Duration(milliseconds: 40));
            if (ready()) return;
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          }
          fail('Timed out at $step');
        }
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pump();
          await tester.tap(f);
          await tester.pump();
        }
        Future<void> board(Client c, bool staff) async {
          await tester.pumpWidget(const SizedBox());
          api = c;
          await tester.pumpWidget(MaterialApp(home: Scaffold(
            body: Board('lost', staff, () {}),
          )));
          await waitFor(() => find.byType(LinearProgressIndicator).evaluate().isEmpty,
              'board loading');
          expect(find.text(t('Could not load the board.', 'बोर्ड की जानकारी नहीं मिली।')), findsNothing);
        }

        final title = lost ? t('Wallet', 'बटुआ') : t('Keys', 'चाबियाँ');
        final area = t('School', 'विद्यालय');
        final detail = t('Green', 'हरा');
        final person = t('Demo Owner', 'परीक्षण निवासी');
        const phone = '9000000001';
        await board(owner, false);
        await tap(find.widgetWithText(FilledButton, boardLabel(kind)));
        await tester.pumpAndSettle();
        expect(tester.widget<EntryForm>(find.byType(EntryForm)).kind, kind);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), title);
        await tester.enterText(fields.at(1), area);
        await tester.enterText(find.byType(TextField).at(2), detail);
        await tap(find.text(lost ? t('Camera', 'कैमरा') : t('Gallery', 'गैलरी')));
        await tester.pumpAndSettle();
        expect(picks, 1);
        expect(find.byType(Image), findsOneWidget);
        await tester.enterText(fields.at(2), person);
        await tester.enterText(fields.at(3), phone);
        final submit = find.widgetWithText(FilledButton, t('Submit', 'भेजें'));
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        await tap(find.byType(CheckboxListTile));
        await tap(submit);
        await waitFor(() => find.byType(EntryForm).evaluate().isEmpty &&
            find.text(t('Under review', 'समीक्षाधीन')).evaluate().isNotEmpty, 'submission');

        // The four titles are constant fixtures. No user data enters this query.
        String stored(String state) {
          final result = Process.runSync('psql', ['-XAt', '-v', 'ON_ERROR_STOP=1', '-c',
            "select row_to_json(r) from (select id,kind,title,place,detail,person,phone,state,"
            "reviewed_by is not null as reviewed, encode(image,'base64') as photo "
            "from mysociety.community_board where title='$title') r"]);
          expect(result.exitCode, 0);
          final row = jsonDecode(result.stdout as String);
          expect(row['kind'], kind);
          expect(row['title'], title);
          expect(row['place'], area);
          expect(row['detail'], detail);
          expect(row['person'], person);
          expect(row['phone'], phone);
          expect(row['state'], state);
          expect(row['reviewed'], state == 'active');
          final bytes = base64Decode((row['photo'] as String).replaceAll('\n', ''));
          expect(bytes.take(2), [255, 216]);
          return row['id'];
        }
        final id = stored('pending');
        await tester.runAsync(() async {
          final hidden = await visitor.call('board', {'section':'lost'});
          expect((hidden['items'] as List).any((x) => x['id'] == id), isFalse);
          await expectLater(visitor.call('boardImage', {'id':id}), throwsA('Unavailable'));
          admin.admin = (await admin.call('login', {
            'email':'admin@demo.example', 'password':Platform.environment['PILOT_PASSWORD'],
          }))['token'];
        });
        await board(admin, true);
        expect(find.text(phone), findsWidgets);
        final target = find.byWidgetPredicate((w) => w is BoardImage && w.id == id);
        expect(target, findsOneWidget);
        final card = find.ancestor(of: target, matching: find.byType(Card)).first;
        final approve = find.descendant(of: card, matching:
            find.widgetWithText(TextButton, t('Approve', 'मंज़ूर करें')));
        expect(approve, findsOneWidget);
        await waitFor(() => find.descendant(of: target, matching: find.byType(Image)).evaluate().isNotEmpty, 'admin photo');
        await tap(approve);
        await tester.pumpAndSettle();
        await tap(find.text(t('Confirm', 'पुष्टि करें')));
        await waitFor(() => find.text(t('Confirm', 'पुष्टि करें')).evaluate().isEmpty &&
            find.widgetWithText(TextButton, t('Approve', 'मंज़ूर करें')).evaluate().isEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty, 'approval');
        expect(stored('active'), id);
        await tester.runAsync(() async {
          final list = await visitor.call('board', {'section':'lost'});
          final row = (list['items'] as List).singleWhere((x) => x['id'] == id);
          expect(row['title'], title);
          expect(row['photo'], true);
          expect(row['person'], isNull);
          expect(row['phone'], isNull);
          final public = await visitor.call('boardImage', {'id':id});
          final inspected = await admin.call('inspectImage', {'id':id});
          expect(public['image'], inspected['image']);
        });
        await board(visitor, false);
        await waitFor(() => find.descendant(of: target, matching: find.byType(Image)).evaluate().isNotEmpty, 'public photo');
        expect(find.text(phone), findsNothing);
        expect(find.text(person), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }
  }
}
