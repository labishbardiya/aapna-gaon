part of 'main.dart';

// Local reading aid only. Preserve the roll spelling alongside it. Never send
// names or identifiers to a translation provider.
String slipName(String original) {
  if (hi || !RegExp('[ऀ-ॿ]').hasMatch(original)) return original;
  const consonants = {
    'क': 'k',
    'ख': 'kh',
    'ग': 'g',
    'घ': 'gh',
    'ङ': 'ng',
    'च': 'ch',
    'छ': 'chh',
    'ज': 'j',
    'झ': 'jh',
    'ञ': 'ny',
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
    'ज़': 'z',
    'फ़': 'f',
  };
  const signs = {
    'ा': 'a',
    'ि': 'i',
    'ी': 'ee',
    'ु': 'u',
    'ू': 'oo',
    'े': 'e',
    'ै': 'ai',
    'ो': 'o',
    'ौ': 'au',
    'ृ': 'ri',
    '्': '',
  };
  const other = {
    'अ': 'a',
    'आ': 'a',
    'इ': 'i',
    'ई': 'ee',
    'उ': 'u',
    'ऊ': 'oo',
    'ए': 'e',
    'ऐ': 'ai',
    'ओ': 'o',
    'औ': 'au',
    'ऋ': 'ri',
    'ं': 'n',
    'ँ': 'n',
    'ः': 'h',
    '़': '',
  };
  final latin = original.replaceAllMapped(RegExp(r'[ऀ-ॿ]+'), (match) {
    final word = match[0]!;
    var out = '';
    for (var i = 0; i < word.length; i++) {
      final c = word[i];
      if (consonants.containsKey(c)) {
        out += consonants[c]!;
        if (i + 1 < word.length && signs.containsKey(word[i + 1])) {
          out += signs[word[++i]]!;
        } else if (i + 1 < word.length) {
          out += 'a';
        }
      } else {
        out += other[c] ?? signs[c] ?? c;
      }
    }
    if (out.endsWith('ee')) out = out.substring(0, out.length - 2) + 'i';
    return out.isEmpty ? word : out[0].toUpperCase() + out.substring(1);
  });
  return latin == original || RegExp('[ऀ-ॿ]').hasMatch(latin)
      ? original
      : '$latin ($original)';
}

class SlipLayout extends StatelessWidget {
  const SlipLayout({
    super.key,
    required this.name,
    required this.ward,
    required this.serial,
    required this.details,
  });
  final String name;
  final int ward, serial;
  final Map<String, dynamic> details;

  @override
  Widget build(BuildContext context) {
    final area = wardDirectory[ward - 1];
    String value(String k, [String fallback = '—']) {
      final s = details[k]?.toString().trim() ?? '';
      return s.isEmpty ? fallback : s;
    }

    Widget cell(String label, String text, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 5),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label : ',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(
              text: text,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ),
        style: const TextStyle(color: Colors.black, fontSize: 16, height: 1.35),
      ),
    );
    Widget field(String label, String key) {
      final raw = value('${key}Text', value(key, ''));
      if (!raw.startsWith('iVBOR')) {
        final display = switch (raw) {
          '' => t('Not listed', 'सूची में नहीं'),
          'M' when key == 'sex' => t('Male', 'पुरुष'),
          'F' when key == 'sex' => t('Female', 'महिला'),
          _ => raw,
        };
        return cell(label, display);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 5),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 3,
          children: [
            Text(
              '$label :',
              style: const TextStyle(
                color: Colors.black,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            Image.memory(
              base64Decode(raw),
              height: MediaQuery.textScalerOf(context)
                  .scale(key == 'sex' ? 19 : 15),
              fit: BoxFit.contain,
              semanticLabel: t('From voter roll', 'मतदाता सूची से'),
            ),
          ],
        ),
      );
    }

    final village = value('village', t(area['villageEn'], area['villageHi']));
    final rows = [
      [
        cell(t('Serial', 'क्रमांक'), '$serial', bold: true),
        cell(t('Village', 'ग्राम'), village),
      ],
      [
        cell(t('Name', 'नाम'), slipName(name), bold: true),
        cell(t('Ward', 'वार्ड'), '$ward', bold: true),
      ],
      [
        field(t('House', 'मकान संख्या'), 'house'),
        field(t('Voter ID', 'मतदाता आईडी'), 'epic'),
      ],
    ];
    return ColoredBox(
      color: Colors.white,
      child: Builder(
        builder: (context) {
          final wide =
              MediaQuery.sizeOf(context).width - 60 >=
              250 * MediaQuery.textScalerOf(context).scale(16) / 16;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (wide)
                Table(
                  children: [for (final row in rows) TableRow(children: row)],
                )
              else ...[
                for (final i in [0, 1])
                  for (final row in rows) row[i],
              ],
              field(t('Sex', 'लिंग'), 'sex'),
              if (details['relationText'] case final String text
                  when text.trim().isNotEmpty)
                cell(switch (details['relationship']) {
                  'father' => t('Father', 'पिता'),
                  'husband' => t('Husband', 'पति'),
                  _ => t('Father / husband', 'पिता / पति'),
                }, slipName(text)),
              if (details['relation'] case final String relation
                  when relation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 5,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(
                          'Father / husband · Original',
                          'पिता / पति · मूल प्रति',
                        ),
                      ),
                      Image.memory(
                        base64Decode(relation),
                        height: MediaQuery.textScalerOf(context).scale(22),
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.contain,
                        semanticLabel: t(
                          "Father or husband's name from voter roll",
                          'मतदाता सूची से पिता या पति का नाम',
                        ),
                      ),
                    ],
                  ),
                )
              else if (value('relationText', '').isEmpty)
                cell(
                  t('Father / husband', 'पिता / पति'),
                  t('Not listed', 'सूची में नहीं'),
                ),
              const Divider(),

              Text(
                t('Unofficial slip', 'गैर-आधिकारिक पर्ची'),
                style: const TextStyle(color: rust, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}
