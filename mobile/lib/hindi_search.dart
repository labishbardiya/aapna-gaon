// A spelling key for lookup only. Never use it to identify a person.
const _letters = {
  'अ': 'a',
  'आ': 'a',
  'ा': 'a',
  'इ': 'i',
  'ई': 'i',
  'ि': 'i',
  'ी': 'i',
  'उ': 'u',
  'ऊ': 'u',
  'ु': 'u',
  'ू': 'u',
  'ए': 'e',
  'े': 'e',
  'ऐ': 'ai',
  'ै': 'ai',
  'ओ': 'o',
  'ो': 'o',
  'औ': 'au',
  'ौ': 'au',
  'ृ': 'ri',
  'ऋ': 'ri',
  'क': 'k',
  'ख': 'kh',
  'ग': 'g',
  'घ': 'gh',
  'ङ': 'n',
  'च': 'ch',
  'छ': 'chh',
  'ज': 'j',
  'झ': 'jh',
  'ञ': 'n',
  'ट': 't',
  'ठ': 'th',
  'ड': 'd',
  'ढ': 'dh',
  'ण': 'n',
  'त': 't',
  'थ': 'th',
  'द': 'd',
  'ध': 'dh',
  'न': 'n',
  'प': 'p',
  'फ': 'ph',
  'ब': 'b',
  'भ': 'bh',
  'म': 'm',
  'य': 'y',
  'र': 'r',
  'ल': 'l',
  'व': 'v',
  'श': 'sh',
  'ष': 'sh',
  'स': 's',
  'ह': 'h',
  'ं': 'n',
  'ँ': 'n',
  '्': '',
  '़': '',
  'ड़': 'd',
  'ढ़': 'dh',
  'फ़': 'f',
  'ज़': 'z',
};
final _hindi = RegExp('[ऀ-ॿ]');
final _spaces = RegExp(r'\s+');
final _nonInitialA = RegExp(r'(?<=[a-z])a');
final _digits = RegExp('[०-९]');
String _fold(String text) => text
    .replaceAllMapped(_hindi, (m) => _letters[m[0]] ?? m[0]!)
    .replaceAll('ee', 'i')
    .replaceAll('oo', 'u')
    .replaceAll('w', 'v')
    .replaceAll('ph', 'f')
    .replaceAll('z', 'j')
    .replaceAll('aa', 'a')
    .replaceAll(_nonInitialA, '');

class HindiSearchKey {
  HindiSearchKey(String value)
    : text = value.trim().toLowerCase().replaceAllMapped(
        _digits,
        (m) => '०१२३४५६७८९'.indexOf(m[0]!).toString(),
      );
  final String text;
  late final _parts = text.split(_spaces);
  late final _keys = _parts.map(_fold).toList();
  bool matches(HindiSearchKey query) {
    if (text.contains(query.text)) return true;
    for (var i = 0; i < query._parts.length; i++) {
      final term = query._parts[i];
      if (text.contains(term)) continue;
      final key = query._keys[i];
      if (key.length < 2 ||
          !_keys.any(
            (candidate) =>
                candidate == key ||
                (key.length >= 3 && candidate.startsWith(key)),
          )) {
        return false;
      }
    }
    return true;
  }
}
