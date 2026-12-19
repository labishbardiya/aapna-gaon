import 'package:aapna_gaon/main.dart';
import 'package:aapna_gaon/hindi_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const example =
      '{"name":"दीपा","relative":"मोहन","age":36,"sex":"F","ward":1,"house":"11","serial":1}';
  test('household entries use roll booth and support romanized queries', () {
    final row = parseSlips('[$example]').single;
    expect(row.booth, 35);
    expect(row.search.matches(HindiSearchKey('Deepa')), isTrue);
    expect(row.search.matches(HindiSearchKey('Mohan')), isTrue);
    expect(slipNumber('३५'), 35);
  });
  test(
    'reject duplicate slip keys, invalid wards and unexpected personal data',
    () {
      for (final raw in [
        '[$example,$example]',
        '[${example.replaceAll('"ward":1', '"ward":10')}]',
        '[${example.replaceAll('{', '{"phone":"private",')}]',
      ]) {
        expect(() => parseSlips(raw), throwsFormatException);
      }
    },
  );
}
