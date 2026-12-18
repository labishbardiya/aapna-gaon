part of 'main.dart';

// Deliberately fictional. Do not bundle real electoral rolls into the app.
const examples = [
  (
    name: 'दीपा',
    en: 'Deepa',
    relative: 'मोहन',
    other: 'Mohan',
    age: 36,
    sex: 'F',
    ward: 1,
    booth: 1,
    house: 11,
    serial: 1,
  ),
  (
    name: 'मोहन',
    en: 'Mohan',
    relative: 'हरी',
    other: 'Hari',
    age: 41,
    sex: 'M',
    ward: 1,
    booth: 1,
    house: 11,
    serial: 2,
  ),
  (
    name: 'रीना',
    en: 'Reena',
    relative: 'पूजा',
    other: 'Pooja',
    age: 25,
    sex: 'F',
    ward: 1,
    booth: 1,
    house: 12,
    serial: 3,
  ),
  (
    name: 'विजय',
    en: 'Vijay',
    relative: 'रवि',
    other: 'Ravi',
    age: 62,
    sex: 'M',
    ward: 2,
    booth: 2,
    house: 11,
    serial: 4,
  ),
  (
    name: 'रूपा',
    en: 'Roopa',
    relative: 'विजय',
    other: 'Vijay',
    age: 58,
    sex: 'F',
    ward: 2,
    booth: 2,
    house: 11,
    serial: 5,
  ),
];

class VoterSlips extends StatefulWidget {
  final VoidCallback back;
  const VoterSlips(this.back, {super.key});
  @override
  State<VoterSlips> createState() => _VoterSlips();
}

class _VoterSlips extends State<VoterSlips> {
  final query = TextEditingController();
  Map<String, dynamic> filters = {};
  String? sex;
  int? ward, selected;
  bool family = false;
  String sort = 'serial';
  final boundary = GlobalKey();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> export(String method) async {
    try {
      final box =
          boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes != null)
        await device.invokeMethod(method, bytes.buffer.asUint8List());
    } catch (_) {
      if (mounted)
        message(context, t('Export unavailable', 'निर्यात उपलब्ध नहीं'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final results =
        examples.where((e) {
          final term = query.text.trim().toLowerCase();
          return [
                e.name,
                e.en,
                e.relative,
                e.other,
              ].any((s) => s.toLowerCase().contains(term)) &&
              (ward == null || ward == e.ward) &&
              (sex == null || sex == e.sex) &&
              (filters['house'] == null || filters['house'] == e.house) &&
              (filters['booth'] == null || filters['booth'] == e.booth) &&
              (filters['serial'] == null || filters['serial'] == e.serial) &&
              e.age >= (filters['min'] ?? 0) &&
              e.age <= (filters['max'] ?? 150);
        }).toList()..sort(
          (a, b) => sort == 'age'
              ? a.age.compareTo(b.age)
              : sort == 'name'
              ? a.en.compareTo(b.en)
              : a.serial.compareTo(b.serial),
        );
    final person = examples.where((e) => e.serial == selected).firstOrNull;
    final demo = t(
      'Sample only · Not an official voter slip',
      'केवल नमूना · आधिकारिक मतदाता पर्ची नहीं',
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            BackButton(
              onPressed: () {
                if (person == null) {
                  widget.back();
                } else {
                  setState(() => selected = null);
                }
              },
            ),
            Expanded(
              child: Text(
                t('Voter slips', 'मतदाता पर्ची'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        if (person == null) ...[
          Text(
            demo,
            style: const TextStyle(color: rust, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: query,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: t('Name or relative', 'नाम या रिश्तेदार'),
              suffixIcon: IconButton(
                icon: const Icon(Icons.mic),
                tooltip: t('Speak name', 'नाम बोलें'),
                onPressed: () async {
                  try {
                    final v = await device.invokeMethod<String>(
                      'voice',
                      hi ? 'hi-IN' : 'en-IN',
                    );
                    if (v != null && mounted) setState(() => query.text = v);
                  } catch (_) {
                    if (context.mounted)
                      message(
                        context,
                        t('Voice unavailable', 'आवाज़ उपलब्ध नहीं'),
                      );
                  }
                },
              ),
            ),
          ),
          ExpansionTile(
            title: Text(t('Filters & sorting', 'फ़िल्टर और क्रम')),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final n in [1, 2])
                    FilterChip(
                      selected: ward == n,
                      onSelected: (v) => setState(() => ward = v ? n : null),
                      label: Text('${t("Ward", "वार्ड")} $n'),
                    ),
                  for (final v in ['F', 'M'])
                    FilterChip(
                      selected: sex == v,
                      onSelected: (choose) =>
                          setState(() => sex = choose ? v : null),
                      label: Text(
                        v == 'F' ? t('Female', 'महिला') : t('Male', 'पुरुष'),
                      ),
                    ),
                ],
              ),
              for (final opt in [
                ('house', t('House', 'मकान')),
                ('serial', t('Serial', 'क्रमांक')),
                ('booth', t('Booth', 'बूथ')),
                ('min', t('Minimum age', 'न्यूनतम उम्र')),
                ('max', t('Maximum age', 'अधिकतम उम्र')),
              ])
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: TextField(
                    key: ValueKey('${opt.$1}-${identityHashCode(filters)}'),
                    controller: null,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: opt.$2,
                      hintText: filters[opt.$1]?.toString(),
                    ),
                    onChanged: (v) =>
                        setState(() => filters[opt.$1] = int.tryParse(v)),
                  ),
                ),
              DropdownButton<String>(
                value: sort,
                items: [
                  for (final s in [
                    ('serial', t('Serial', 'क्रमांक')),
                    ('age', t('Age', 'उम्र')),
                    ('name', t('Name', 'नाम')),
                  ])
                    DropdownMenuItem(value: s.$1, child: Text(s.$2)),
                ],
                onChanged: (v) => setState(() => sort = v!),
              ),
              TextButton(
                onPressed: () => setState(() {
                  filters = {};
                  query.clear();
                  ward = null;
                  sex = null;
                  sort = 'serial';
                }),
                child: Text(t('Clear filters', 'फ़िल्टर हटाएँ')),
              ),
            ],
          ),
          Text(
            '${results.length} ${t("sample voters", "नमूना मतदाता")} · ${results.where((x) => x.sex == "F").length} ${t("female", "महिला")} · ${results.where((x) => x.sex == "M").length} ${t("male", "पुरुष")}',
          ),
          for (final e in results)
            Card(
              color: Colors.white,
              child: ListTile(
                title: Text(hi ? e.name : e.en),
                subtitle: Text(
                  '${t("Ward", "वार्ड")} ${e.ward} · ${t("House", "मकान")} ${e.house} · #${e.serial}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() {
                  selected = e.serial;
                  family = false;
                }),
              ),
            ),
        ] else ...[
          SwitchListTile(
            title: Text(t('Family slip', 'परिवार की पर्ची')),
            value: family,
            onChanged: (v) => setState(() => family = v),
          ),
          RepaintBoundary(
            key: boundary,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    demo,
                    style: const TextStyle(
                      color: rust,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${t("Ward", "वार्ड")} ${person.ward} · ${t("Booth", "बूथ")} ${person.booth} · ${t("House", "मकान")} ${person.house}',
                  ),
                  for (final e in examples.where(
                    (v) => family
                        ? v.house == person.house &&
                              v.ward == person.ward &&
                              v.booth == person.booth
                        : v == person,
                  )) ...[
                    const Divider(),
                    Text(
                      '#${e.serial}  ${hi ? e.name : e.en}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 19,
                      ),
                    ),
                    Text(
                      '${t("Relative", "रिश्तेदार")} · ${hi ? e.relative : e.other} · ${e.age} · ${e.sex}',
                    ),
                  ],
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final item in [
                ('saveImage', Icons.download, t('Save', 'सहेजें')),
                ('shareImage', Icons.share, t('Share', 'साझा करें')),
                ('printImage', Icons.print, t('Print', 'प्रिंट')),
              ])
                TextButton.icon(
                  onPressed: () => export(item.$1),
                  icon: Icon(item.$2),
                  label: Text(item.$3),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
