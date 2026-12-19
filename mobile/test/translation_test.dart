import 'package:aapna_gaon/translation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'coalesces requests, skips same-script content and retries failures',
    () async {
      var calls = 0;
      final cache = TranslationCache((value, hindi) async {
        if (++calls == 1) throw Exception('offline');
        return 'पानी';
      });
      expect(await cache.get('पानी', true), 'पानी');
      expect(await cache.get('123', true), '123');
      for (final value in ['AB+', 'A-', 'O+', 'B-', 'AG-123']) {
        expect(await cache.get(value, true), value);
      }
      expect(calls, 0);
      expect(await cache.get('Water', true), 'Water');
      final one = cache.get('Water', true);
      expect(cache.get('Water', true), same(one));
      expect(await one, 'पानी');
      expect(await cache.get('Water', true), 'पानी');
      expect(calls, 2);
    },
  );
  testWidgets('language changes and original content remain accessible', (
    tester,
  ) async {
    final cache = TranslationCache((_, _) async => 'Water');
    Widget build(bool hindi) => MaterialApp(
      home: Scaffold(
        body: PublishedText(
          'पानी',
          hindi: hindi,
          allowOriginal: true,
          cache: cache,
        ),
      ),
    );
    await tester.pumpWidget(build(true));
    expect(find.text('पानी'), findsOneWidget);
    await tester.pumpWidget(build(false));
    await tester.pumpAndSettle();
    expect(find.text('Water'), findsOneWidget);
    await tester.tap(find.textContaining('Show original'));
    await tester.pumpAndSettle();
    expect(find.text('पानी'), findsOneWidget);
  });
}
