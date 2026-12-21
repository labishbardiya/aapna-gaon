import 'package:aapna_gaon/client.dart';
import 'package:aapna_gaon/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final action in ['Cancel', 'Finish', 'Expire', 'Offline']) {
    testWidgets('Single-device notification check $action', (tester) async {
      hi = false;
      final methods = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(device, (call) async {
        methods.add(call.method);
        if (call.method == 'appVersion') return '1.2.3';
        if (call.method == 'startPushTest' && action != 'Offline')
          return 'temporary-code';
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(device, null));
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: NotificationTestVersion())),
      );
      await tester.pumpAndSettle();
      final version = find.text('Aapna Gaon v1.2.3');
      for (var i = 0; i < 6; i++) {
        await tester.tap(version);
      }
      await tester.pumpAndSettle();
      expect(find.text('Start test'), findsNothing);
      await tester.tap(version);
      await tester.pumpAndSettle();
      expect(methods, ['appVersion']);
      await tester.tap(find.text(action == 'Cancel' ? 'Cancel' : 'Start test'));
      await tester.pumpAndSettle();
      if (action == 'Cancel') {
        expect(methods, ['appVersion']);
        return;
      }
      expect(methods, ['appVersion', 'startPushTest']);
      expect(
        find.textContaining(
          action == 'Offline' ? 'Check internet' : 'temporary-code',
        ),
        findsOneWidget,
      );
      if (action == 'Expire') {
        await tester.pump(const Duration(minutes: 5));
      } else {
        await tester.tap(find.text('Finish'));
      }
      await tester.pumpAndSettle();
      expect(find.text('temporary-code'), findsNothing);
      expect(methods, ['appVersion', 'startPushTest', 'finishPushTest']);
    });
  }
}
