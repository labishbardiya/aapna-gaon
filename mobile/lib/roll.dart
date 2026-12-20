part of 'main.dart';

class RollLookup extends StatefulWidget {
  const RollLookup({super.key, this.back});
  final VoidCallback? back;
  @override
  State<RollLookup> createState() => _RollLookupState();
}

class _RollLookupState extends State<RollLookup> {
  bool closeDetail() {
    if (result == null) return false;
    setState(() {
      result = null;
    });
    return true;
  }

  final boundary = GlobalKey();
  final query = TextEditingController();
  final house = TextEditingController();
  final serial = TextEditingController();
  int? filter;
  int generation = 0;
  Timer? timer;
  bool loading = false;
  List items = [];
  String? error;
  RowData? result;
  String name = '';

  @override
  void dispose() {
    timer?.cancel();
    query.dispose();
    house.dispose();
    serial.dispose();
    super.dispose();
  }

  void changed() {
    timer?.cancel();
    final request = ++generation;
    final value = query.text.trim();
    setState(() {
      error = null;
      items = [];
      loading = value.length >= 2;
    });
    if (!loading) return;
    timer = Timer(
      const Duration(milliseconds: 325),
      () => load(request, {
        'mode': 'suggest',
        'name': value,
        if (filter != null) 'ward': filter,
        if (house.text.isNotEmpty) 'house': slipNumber(house.text),
        if (serial.text.isNotEmpty) 'serial': slipNumber(serial.text),
      }),
    );
  }

  Future<void> load(int request, RowData fields) async {
    try {
      final data = await api.call('electoral', fields);
      if (!mounted || request != generation) return;
      if (fields['mode'] == 'open') {
        if (data['matched'] != true) throw StateError('Missing slip');
        result = data;
      } else {
        items = data['items'];
        if (items.isEmpty)
          error = t(
            'No matches. Try another spelling or remove filters.',
            'कोई मिलान नहीं मिला। वर्तनी बदलें या फ़िल्टर हटाएँ।',
          );
      }
    } catch (e) {
      if (!mounted || request != generation) return;
      error = e.toString().contains('later')
          ? t('Try again in a minute.', 'एक मिनट बाद कोशिश करें।')
          : t(
              'Search unavailable. Check your connection.',
              'खोज उपलब्ध नहीं है। कनेक्शन जाँचें।',
            );
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  Widget number(TextEditingController controller, String title) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp('[0-9०-९]')),
      LengthLimitingTextInputFormatter(6),
    ],
    decoration: InputDecoration(labelText: title),
    onChanged: (_) => changed(),
  );

  @override
  Widget build(BuildContext context) {
    final admin = api.admin != null;
    final record = admin ? result : null;
    final int? ward = record?['ward'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      children: [
        Row(
          children: [
            BackButton(
              onPressed: () {
                if (!closeDetail()) widget.back?.call();
              },
            ),
            Expanded(
              child: Text(
                t('Voter slips', 'मतदाता पर्ची'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!admin) ...[
          Text(
            t(
              'Use the Rajasthan State Election Commission website to find your voter details. Individual records in Aapna Gaon are restricted to admins.',
              'अपनी मतदाता जानकारी राजस्थान राज्य निर्वाचन आयोग की वेबसाइट पर खोजें। अपना गाँव में व्यक्तिगत रिकॉर्ड सिर्फ़ प्रशासक देख सकते हैं।',
            ),
            style: const TextStyle(fontSize: 16, height: 1.5),
          ),
        ] else if (record == null)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: query,
                maxLength: 80,
                onChanged: (_) => changed(),
                decoration: InputDecoration(
                  labelText: t(
                    'Name · Hindi or English',
                    'नाम · हिंदी या अंग्रेज़ी',
                  ),
                  counterText: '',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: t('Clear search', 'खोज हटाएँ'),
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            query.clear();
                            changed();
                          },
                        ),
                ),
              ),
              Text(
                t(
                  'Type your name to search the 2026 roll.',
                  '2026 की सूची में अपना नाम खोजें।',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                maintainState: true,
                title: Text(t('Optional filters', 'वैकल्पिक फ़िल्टर')),
                children: [
                  DropdownButtonFormField<int>(
                    decoration: InputDecoration(labelText: t('Ward', 'वार्ड')),
                    initialValue: filter ?? 0,
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(t('All wards', 'सभी वार्ड')),
                      ),
                      for (final w in wardDirectory)
                        DropdownMenuItem<int>(
                          value: w['id'],
                          child: Text(w['id'].toString()),
                        ),
                    ],
                    onChanged: (v) {
                      filter = v == 0 ? null : v;
                      changed();
                    },
                  ),
                  number(house, t('House number', 'मकान संख्या')),
                  number(serial, t('Roll serial', 'मतदाता क्रमांक')),
                ],
              ),
              if (loading) const LinearProgressIndicator(),
              if (error != null) Text(error!),
              for (final item in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item['label']),
                  subtitle: Text("${t('Ward', 'वार्ड')} ${item['ward']}"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: loading
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          name = item['label'];
                          setState(() {
                            loading = true;
                            error = null;
                          });
                          load(++generation, {
                            'mode': 'open',
                            'token': item['token'],
                          });
                        },
                ),
              if (items.length == 8)
                Text(
                  t(
                    'Type more letters or filter to narrow results.',
                    'और अक्षर लिखें या फ़िल्टर लगाएँ।',
                  ),
                ),
            ],
          )
        else
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (record['image'] != null)
                Image.memory(
                  base64Decode(record['image']),
                  semanticLabel: name,
                ),
              RepaintBoundary(
                key: boundary,
                child: Container(
                  width: 560,
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: SlipLayout(
                    name: name,
                    ward: ward!,
                    serial: record['serial'],
                    details: record['details'] ?? const <String, dynamic>{},
                  ),
                ),
              ),
            ],
          ),
        if (record == null) ...[
          const Divider(height: 32),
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
          if (!admin) ...[
            const Divider(height: 32),
            Text(
              t('Dhindha ward maps', 'ढींढा के वार्ड नक्शे'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final w in wardDirectory)
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: Text("${t('Ward', 'वार्ड')} ${w['id']}"),
                subtitle: Text(t(w['villageEn'], w['villageHi'])),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showWardMap(context, w['id']),
              ),
          ],
        ] else
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (final action in [
                ('saveImage', t('Save', 'सहेजें')),
                ('printImage', t('Print', 'प्रिंट')),
              ])
                TextButton(
                  onPressed: () => exportSlip(context, boundary, action.$1),
                  child: Text(action.$2),
                ),
            ],
          ),
      ],
    );
  }
}
