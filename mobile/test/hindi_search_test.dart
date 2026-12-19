import 'package:aapna_gaon/hindi_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mixed script names, vowel variants, digits and negatives', () {
    for (final pair in [
      ('राम कुमार', 'ram kumar'),
      ('सीता देवी', 'Seeta devi'),
      ('Ramesh Sharma', 'रमेश शर्मा'),
      ('राजेश वर्मा', 'rajesh वर्मा'),
      ('वार्ड ७', '7'),
    ]) {
      expect(
        HindiSearchKey(pair.$1).matches(HindiSearchKey(pair.$2)),
        isTrue,
        reason: pair.toString(),
      );
    }
    expect(
      HindiSearchKey('राम कुमार').matches(HindiSearchKey('ram singh')),
      isFalse,
    );
  });
}
