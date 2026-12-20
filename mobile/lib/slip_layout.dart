part of 'main.dart';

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

    final sex = switch (value('sex')) {
      'M' => t('Male', 'पुरुष'),
      'F' => t('Female', 'महिला'),
      'O' => t('Other', 'अन्य'),
      _ => value('sex'),
    };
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
    final village = value('village', t(area['villageEn'], area['villageHi']));
    final rows = [
      [
        cell(t('Serial', 'क्रमांक'), '$serial', bold: true),
        cell(t('Village', 'ग्राम'), village),
      ],
      [
        cell(t('Name', 'नाम'), name, bold: true),
        cell(t('Ward', 'वार्ड'), '$ward', bold: true),
      ],
      [
        cell(t('Father / spouse', 'पिता/ पति'), value('relative')),
        cell(t('Voter ID', 'मतदाता आईडी'), value('epic')),
      ],
      [
        cell(t('House', 'मकान संख्या'), value('house')),
        cell(t('Age / sex', 'आयु / लिंग'), "${value('age')} / $sex"),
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
              const Divider(),
              Text("${t('Polling booth', 'मतदान केंद्र')} ${area['booth']}"),
              Text(t(area['stationEn'], area['stationHi'])),
              Text(
                t(
                  '7 Oct 2026 · Unofficial copy · Verify with Rajasthan SEC',
                  '7 अक्टूबर 2026 · गैर-आधिकारिक प्रति · निर्वाचन आयोग से पुष्टि करें',
                ),
                style: const TextStyle(color: rust, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<Map<String, String>?> editSlipFields(
  BuildContext context,
  Map<String, String> current, {
  bool household = false,
}) {
  final draft = Map.of(current);
  return showDialog<Map<String, String>>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(t('Details for this copy', 'इस प्रति का विवरण')),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t(
              'Optional. These details stay on this screen and appear in exports.',
              'वैकल्पिक। ये विवरण केवल इस स्क्रीन और आपकी बनाई प्रति में दिखेंगे।',
            ),
          ),
          for (final field in {
            'village': t('Village', 'ग्राम'),
            if (!household) ...{
              'relative': t('Father / spouse', 'पिता/ पति'),
              'house': t('House number', 'मकान संख्या'),
              'age': t('Age', 'आयु'),
              'sex': t('Sex', 'लिंग'),
            },
            'epic': t('Voter ID', 'मतदाता आईडी'),
          }.entries)
            TextFormField(
              initialValue: draft[field.key],
              maxLength: field.key == 'age' ? 3 : 60,
              enableSuggestions: false,
              autocorrect: false,
              keyboardType: field.key == 'age'
                  ? TextInputType.number
                  : TextInputType.text,
              inputFormatters: field.key == 'age'
                  ? [FilteringTextInputFormatter.allow(RegExp('[0-9०-९]'))]
                  : null,
              decoration: InputDecoration(
                labelText: field.value,
                counterText: '',
              ),
              onChanged: (v) => draft[field.key] = v.trim(),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(t('Cancel', 'रद्द करें')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, draft),
          child: Text(t('Apply', 'लागू करें')),
        ),
      ],
    ),
  );
}
