import 'package:aapna_gaon/translation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('preserves closure meaning and never matches a negation', () {
    expect(
      civicTranslation('कल स्कूल बंद रहेगा।', false),
      'School will be closed tomorrow.',
    );
    expect(
      civicTranslation('Water supply will be interrupted today.', true),
      'आज पानी बंद रहेगा।',
    );
    expect(civicTranslation('कल स्कूल बंद नहीं रहेगा', false), isNull);
  });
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

  test(
    'translates both scripts without changing identifiers or links',
    () async {
      final cache = TranslationCache(
        (text, hindi) async => hindi ? 'पानी' : 'Water',
      );
      expect(
        await cache.get('Water पानी AG-12 AB+ https://example.org', true),
        'पानी पानी AG-12 AB+ https://example.org',
      );
      expect(
        await cache.get('Water पानी AG-12 AB+ https://example.org', false),
        'Water Water AG-12 AB+ https://example.org',
      );
      var count = 0;
      final unchanged = TranslationCache(
        (s, h) async => ++count == 1 ? s : 'Water',
      );
      expect(await unchanged.get('पानी', false), 'पानी');
      expect(await unchanged.get('पानी', false), 'Water');
    },
  );

  testWidgets(
    'fresh announcements replace stale translations in either language',
    (tester) async {
      final cache = TranslationCache(
        (s, h) async =>
            {'Water': 'पानी', 'School': 'स्कूल', 'बंद': 'Closed'}[s]!,
      );
      Future<void> show(String s, bool hindi) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PublishedText(s, hindi: hindi, cache: cache),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show('Water', true);
      expect(find.text('पानी'), findsOneWidget);
      await show('School', true);
      expect(find.text('स्कूल'), findsOneWidget);
      await show('बंद', false);
      expect(find.text('Closed'), findsOneWidget);
    },
  );
}
