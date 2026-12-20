part of 'main.dart';

class RollLookup extends StatefulWidget {
  const RollLookup({super.key});
  @override
  State<RollLookup> createState() => _RollLookupState();
}

class _RollLookupState extends State<RollLookup> {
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
    final record = result;
    final int? ward = record?['ward'];
    final area = ward == null ? null : wardDirectory[ward - 1];
    return AlertDialog(
      title: Text(t('Dhindha voter slip', 'ढीण्ढा मतदाता पर्ची')),
      content: SingleChildScrollView(
        child: record == null
            ? Column(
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
                    ),
                  ),
                  Text(
                    t(
                      'Type at least 2 letters. Search uses the village server.',
                      'कम से कम 2 अक्षर लिखें। खोज गाँव के सर्वर पर होगी।',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    maintainState: true,
                    title: Text(t('Optional filters', 'वैकल्पिक फ़िल्टर')),
                    children: [
                      DropdownButtonFormField<int>(
                        decoration: InputDecoration(
                          labelText: t('Ward', 'वार्ड'),
                        ),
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
            : RepaintBoundary(
                key: boundary,
                child: ColoredBox(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t(
                            'Dhindha · 7 October 2026',
                            'ढीण्ढा · 7 अक्टूबर 2026',
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Divider(),
                        Image.memory(
                          base64Decode(record['image']),
                          semanticLabel: name,
                        ),
                        Text(
                          "${t('Ward', 'वार्ड')} $ward · ${t('Serial', 'क्रमांक')} ${record['serial']}",
                        ),
                        Text(
                          "${t('Polling booth', 'मतदान केंद्र')} ${area!['booth']}",
                        ),
                        Text(t(area['stationEn'], area['stationHi'])),
                        const Divider(),
                        Text(
                          t(
                            'Unofficial reference. Verify your name and current polling details with Rajasthan SEC.',
                            'केवल जानकारी हेतु। नाम और वर्तमान मतदान केंद्र की पुष्टि निर्वाचन आयोग से करें।',
                          ),
                          style: const TextStyle(color: rust),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Close', 'बंद करें')),
        ),
        if (record != null) ...[
          TextButton(
            onPressed: () => setState(() => result = null),
            child: Text(t('Back', 'वापस')),
          ),
          for (final action in [
            ('saveImage', t('Save', 'सहेजें')),
            ('printImage', t('Print', 'प्रिंट')),
          ])
            TextButton(
              onPressed: () => exportSlip(context, boundary, action.$1),
              child: Text(action.$2),
            ),
        ],
      ],
    );
  }
}
