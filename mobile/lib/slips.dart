part of 'main.dart';

const slipStorageKey = 'dhindha2026.family.v1';

int? slipNumber(String input) {
  var s = input.trim();
  for (var n = 0; n < 10; n++) {
    s = s.replaceAll('०१२३४५६७८९'[n], n.toString());
  }
  return int.tryParse(s, radix: 10);
}

class HouseholdSlip {
  final RowData data;
  final HindiSearchKey search;
  String get name => data['name'];
  String get en => data['en'] ?? name;
  String get relative => data['relative'];
  String get sex => data['sex'];
  int get age => data['age'];
  int get ward => data['ward'];
  String get house => data['house'];
  int get serial => data['serial'];
  String get id => '$ward/$serial';
  RowData get area => wardDirectory.firstWhere((w) => w['id'] == ward);
  int get booth => area['booth'];
  HouseholdSlip._(this.data)
    : search = HindiSearchKey(
        [
          data['name'],
          data['en'],
          data['relative'],
        ].whereType<String>().join(' '),
      );
}

List<HouseholdSlip> parseSlips(String raw) {
  if (raw.length > 32000) throw const FormatException();
  final rows = jsonDecode(raw);
  if (rows is! List || rows.isEmpty || rows.length > 32)
    throw const FormatException();
  final slips = <HouseholdSlip>[];
  final ids = <String>{};
  for (final r in rows) {
    if (r is! RowData ||
        r.keys.any(
          (k) => !const [
            'name',
            'relative',
            'en',
            'age',
            'sex',
            'ward',
            'house',
            'serial',
          ].contains(k),
        ))
      throw const FormatException();
    for (final k in [
      'name',
      'relative',
      'house',
      if (r.containsKey('en')) 'en',
    ]) {
      if (r[k] is! String || r[k].trim().isEmpty || r[k].length > 100)
        throw const FormatException();
      r[k] = r[k].trim();
    }
    if (r['age'] is! int ||
        r['age'] < 18 ||
        r['age'] > 150 ||
        r['ward'] is! int ||
        !wardDirectory.any((w) => w['id'] == r['ward']) ||
        r['serial'] is! int ||
        r['serial'] < 1 ||
        !['M', 'F', 'O'].contains(r['sex']))
      throw const FormatException();
    final slip = HouseholdSlip._(r);
    if (!ids.add(slip.id)) throw const FormatException();
    slips.add(slip);
  }
  return slips;
}

class VoterSlips extends StatefulWidget {
  final VoidCallback back;
  const VoterSlips(this.back, {super.key});
  @override
  State<VoterSlips> createState() => _VoterSlips();
}

class _VoterSlips extends State<VoterSlips> {
  bool closeDetail() {
    if (selected == null) return false;
    setState(() => selected = null);
    return true;
  }

  final query = TextEditingController();
  Map<String, dynamic> filters = {};
  String? sex;
  int? ward;
  String? selected;
  List<HouseholdSlip> saved = [];
  final vault = const FlutterSecureStorage();
  bool busy = true, failed = false;
  @override
  void initState() {
    super.initState();
    readSlips();
  }

  Future<void> readSlips() async {
    try {
      final raw = await vault.read(key: slipStorageKey);
      final rows = raw == null ? <HouseholdSlip>[] : parseSlips(raw);
      if (mounted)
        setState(() {
          saved = rows;
          failed = false;
        });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> persist(List<HouseholdSlip> rows) async {
    setState(() => busy = true);
    try {
      if (rows.isEmpty) {
        await vault.delete(key: slipStorageKey);
      } else {
        final raw = jsonEncode(rows.map((e) => e.data).toList());
        parseSlips(raw);
        await vault.write(key: slipStorageKey, value: raw);
      }
      if (mounted)
        setState(() {
          saved = rows;
          selected = null;
          query.clear();
          filters = {};
          ward = null;
          sex = null;
        });
    } catch (_) {
      if (mounted)
        message(context, t('Could not save slips', 'पर्ची सहेजी नहीं गई'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addSlip(bool paste) async {
    final form = GlobalKey<FormState>();
    final values = <String, String>{};
    final labels = paste
        ? {'json': t('Paste household JSON', 'परिवार का JSON पेस्ट करें')}
        : {
            'name': t('Name', 'नाम'),
            'relative': t('Relative', 'रिश्तेदार'),
            'house': t('House', 'मकान'),
            'ward': t('Ward (1–9)', 'वार्ड (1–9)'),
            'serial': t('Serial', 'क्रमांक'),
            'age': t('Age', 'उम्र'),
            'sex': t('Sex (F, M, O)', 'लिंग (F, M, O)'),
          };
    String? error;
    final rows = await showDialog<List<HouseholdSlip>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          scrollable: true,
          title: Text(t('Add household slips', 'परिवार की पर्ची जोड़ें')),
          content: Form(
            key: form,
            child: Column(
              children: [
                Text(
                  t(
                    'Use your own roll details. Anyone with access to this device can see saved slips.',
                    'अपनी मतदाता सूची से विवरण भरें। इस फ़ोन का उपयोग करने वाले लोग सहेजी गई पर्चियाँ देख सकते हैं।',
                  ),
                ),
                for (final k in labels.keys)
                  TextFormField(
                    decoration: InputDecoration(labelText: labels[k]),
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLines: paste ? 5 : 1,
                    maxLength: paste ? 32000 : 100,
                    onChanged: (v) => values[k] = v.trim(),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? t('Required', 'ज़रूरी')
                        : null,
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: rust)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                try {
                  final raw = paste
                      ? values['json']!
                      : jsonEncode([
                          {
                            ...values,
                            'sex': values['sex']!.toUpperCase(),
                            for (final k in ['ward', 'age', 'serial'])
                              k: slipNumber(values[k]!),
                          },
                        ]);
                  final next = [...saved, ...parseSlips(raw)];
                  parseSlips(jsonEncode(next.map((e) => e.data).toList()));
                  Navigator.pop(c, next);
                } catch (_) {
                  update(
                    () => error = t(
                      'Check fields, duplicate ward and serial, or 32-slip limit.',
                      'जानकारी, वार्ड और क्रमांक का दोहराव या 32 पर्चियों की सीमा जाँचें।',
                    ),
                  );
                }
              },
              child: Text(t('Save', 'सहेजें')),
            ),
          ],
        ),
      ),
    );
    if (mounted && rows != null) await persist(rows);
  }

  bool family = false;
  String sort = 'serial';
  final boundary = GlobalKey();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = HindiSearchKey(query.text);
    final results =
        saved.where((e) {
          return (query.text.trim().isEmpty || e.search.matches(q)) &&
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
    final person = saved.where((e) => e.id == selected).firstOrNull;
    final notice = t(
      'Saved on this device · Unofficial slip',
      'इस फ़ोन में सहेजी गई · आधिकारिक मतदाता पर्ची नहीं',
    );
    return ListView(
      key: PageStorageKey(person?.serial ?? -1),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            BackButton(onPressed: widget.back),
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
          FilledButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const RollLookup(),
            ),
            icon: const Icon(Icons.search),
            label: Text(
              t('Search 2026 voter roll', '2026 मतदाता सूची में खोजें'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            notice,
            style: const TextStyle(color: rust, fontWeight: FontWeight.bold),
          ),
          TextButton.icon(
            icon: const Icon(Icons.open_in_new),
            label: Text(
              t(
                'Find a voter · Rajasthan SEC',
                'मतदाता खोजें · राजस्थान निर्वाचन आयोग',
              ),
            ),
            onPressed: () async {
              try {
                if (await device.invokeMethod<bool>('voterSearch') == true)
                  return;
              } on PlatformException {
                // The device may have no browser.
              }
              if (context.mounted)
                message(context, 'sec.rajasthan.gov.in → Search Voter');
            },
          ),
          if (busy)
            const LinearProgressIndicator()
          else if (failed)
            TextButton(
              onPressed: () {
                setState(() => busy = true);
                readSlips();
              },
              child: Text(
                t(
                  'Cannot open slips. Retry',
                  'पर्चियाँ नहीं खुलीं। फिर कोशिश करें',
                ),
              ),
            )
          else
            Wrap(
              children: [
                TextButton.icon(
                  onPressed: () => addSlip(false),
                  icon: const Icon(Icons.add),
                  label: Text(t('Add slip', 'पर्ची जोड़ें')),
                ),
                TextButton(
                  onPressed: () => addSlip(true),
                  child: Text(t('Import JSON', 'JSON जोड़ें')),
                ),
              ],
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
                  for (final n in wardDirectory.map((w) => w['id'] as int))
                    FilterChip(
                      selected: ward == n,
                      onSelected: (v) => setState(() => ward = v ? n : null),
                      label: Text('${t("Ward", "वार्ड")} $n'),
                    ),
                  for (final v in ['F', 'M', 'O'])
                    FilterChip(
                      selected: sex == v,
                      onSelected: (choose) =>
                          setState(() => sex = choose ? v : null),
                      label: Text(
                        v == 'O'
                            ? t('Other', 'अन्य')
                            : v == 'F'
                            ? t('Female', 'महिला')
                            : t('Male', 'पुरुष'),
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
                    keyboardType: opt.$1 == "house"
                        ? TextInputType.text
                        : TextInputType.number,
                    inputFormatters: opt.$1 == "house"
                        ? null
                        : [
                            FilteringTextInputFormatter.allow(
                              RegExp("[0-9०-९]"),
                            ),
                          ],
                    decoration: InputDecoration(
                      labelText: opt.$2,
                      hintText: filters[opt.$1]?.toString(),
                    ),
                    onChanged: (v) => setState(
                      () => filters[opt.$1] = opt.$1 == "house"
                          ? (v.trim().isEmpty ? null : v.trim())
                          : slipNumber(v),
                    ),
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
            '${results.length} ${t("saved voters", "सहेजे गए मतदाता")} · ${results.where((x) => x.sex == "F").length} ${t("female", "महिला")} · ${results.where((x) => x.sex == "M").length} ${t("male", "पुरुष")}',
          ),
          if (results.isEmpty && !busy && !failed)
            Text(
              saved.isEmpty
                  ? t(
                      'Add your slip or find your polling station below.',
                      'अपनी पर्ची जोड़ें या नीचे मतदान केंद्र खोजें।',
                    )
                  : t('No matching slips', 'कोई पर्ची नहीं मिली'),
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
                  selected = e.id;
                  family = false;
                }),
              ),
            ),
          const Divider(),
          Text(
            t('Polling stations · October 2026', 'मतदान केंद्र · अक्टूबर 2026'),
          ),
          for (final w in wardDirectory)
            if ((ward == null || ward == w['id']) &&
                (filters['booth'] == null || filters['booth'] == w['booth']) &&
                (matchesWard(w, query.text) ||
                    HindiSearchKey(w.values.whereType<String>().join(' '))
                        .matches(q)))
              ListTile(
                title: Text(
                  "${t('Ward', 'वार्ड')} ${w['id']} · ${t('Booth', 'बूथ')} ${w['booth']}",
                ),
                subtitle: Text(t(w['stationEn'], w['stationHi'])),
                onTap: () => showWardMap(context, w['id']),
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
                    notice,
                    style: const TextStyle(
                      color: rust,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${t("Ward", "वार्ड")} ${person.ward} · ${t("Booth", "बूथ")} ${person.booth} · ${t("House", "मकान")} ${person.house}',
                  ),
                  Text(t(person.area['stationEn'], person.area['stationHi'])),
                  for (final e in saved.where(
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
                      '${t("Relative", "रिश्तेदार")} · ${e.relative} · ${e.age} · ${e.sex}',
                    ),
                  ],
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text(
                              t(
                                'Remove this slip from the device?',
                                'इस फ़ोन से पर्ची हटाएँ?',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c),
                                child: Text(t('Cancel', 'रद्द करें')),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: Text(t('Remove', 'हटाएँ')),
                              ),
                            ],
                          ),
                        );
                        if (mounted && ok == true)
                          await persist(
                            saved.where((e) => e != person).toList(),
                          );
                      },
                child: Text(t('Remove slip', 'पर्ची हटाएँ')),
              ),
              for (final item in [
                ('saveImage', Icons.download, t('Save', 'सहेजें')),
                ('shareImage', Icons.share, t('Share', 'साझा करें')),
                ('printImage', Icons.print, t('Print', 'प्रिंट')),
              ])
                TextButton.icon(
                  onPressed: () => exportSlip(context, boundary, item.$1),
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

Future<void> exportSlip(
  BuildContext context,
  GlobalKey boundary,
  String method,
) async {
  try {
    final box =
        boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes != null)
      await device.invokeMethod(method, bytes.buffer.asUint8List());
  } catch (_) {
    if (context.mounted)
      message(context, t('Export unavailable', 'निर्यात उपलब्ध नहीं'));
  }
}
