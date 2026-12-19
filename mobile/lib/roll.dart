part of 'main.dart';

class RollLookup extends StatefulWidget {
  const RollLookup({super.key});
  @override
  State<RollLookup> createState() => _RollLookupState();
}

class _RollLookupState extends State<RollLookup> {
  final form = GlobalKey<FormState>();
  final boundary = GlobalKey();
  String name = '', number = '';
  int? ward;
  bool serial = false, loading = false;
  String? error;
  RowData? result;

  Future<void> search() async {
    if (loading || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await api.call('electoral', {
        'name': name.trim(),
        'ward': ward,
        'kind': serial ? 'serial' : 'house',
        'number': slipNumber(number),
      });
      if (!mounted) return;
      if (data['matched'] == true) {
        result = data;
      } else {
        error = data['ambiguous'] == true
            ? t(
                'Several matches. Use your roll serial number.',
                'एक से अधिक मिलान मिले। मतदाता क्रमांक डालें।',
              )
            : t(
                'No exact match. Check the full Hindi spelling and numbers or use Rajasthan SEC.',
                'मिलान नहीं मिला। हिंदी में पूरा नाम और संख्या जाँचें या निर्वाचन आयोग की वेबसाइट देखें।',
              );
      }
    } catch (e) {
      error = e.toString().contains('later')
          ? t(
              'Too many attempts. Try again in a minute.',
              'एक मिनट बाद फिर कोशिश करें।',
            )
          : t(
              'Search unavailable. Please retry.',
              'खोज उपलब्ध नहीं है। फिर कोशिश करें।',
            );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = result;
    final area = ward == null ? null : wardDirectory[ward! - 1];
    return AlertDialog(
      title: Text(t('Dhindha voter slip', 'ढीण्ढा मतदाता पर्ची')),
      content: SingleChildScrollView(
        child: record == null
            ? Form(
                key: form,
                child: AbsorbPointer(
                  absorbing: loading,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t(
                          'Use your details as printed in the October 2026 roll. Search is sent to the village server.',
                          'अक्टूबर 2026 की सूची के अनुसार अपना विवरण भरें। खोज गाँव के सर्वर पर भेजी जाएगी।',
                        ),
                      ),
                      TextFormField(
                        decoration: InputDecoration(
                          labelText: t(
                            'Full name · Hindi or English',
                            'पूरा नाम · हिंदी या अंग्रेज़ी',
                          ),
                        ),
                        onChanged: (v) => name = v,
                        validator: (v) =>
                            (v ?? '').trim().length < 2 || v!.length > 100
                            ? t('Enter your full name', 'पूरा नाम लिखें')
                            : null,
                      ),
                      DropdownButtonFormField<int>(
                        decoration: InputDecoration(
                          labelText: t('Ward', 'वार्ड'),
                        ),
                        items: [
                          for (final w in wardDirectory)
                            DropdownMenuItem<int>(
                              value: w['id'],
                              child: Text("${w['id']}"),
                            ),
                        ],
                        validator: (v) =>
                            v == null ? t('Select ward', 'वार्ड चुनें') : null,
                        onChanged: (v) => setState(() => ward = v),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final s in [false, true])
                            ChoiceChip(
                              label: Text(
                                s
                                    ? t('Roll serial', 'मतदाता क्रमांक')
                                    : t('House number', 'मकान संख्या'),
                              ),
                              selected: s == serial,
                              onSelected: (_) => setState(() {
                                if (serial != s) {
                                  serial = s;
                                  number = '';
                                  error = null;
                                }
                              }),
                            ),
                        ],
                      ),
                      TextFormField(
                        key: ValueKey(serial),
                        decoration: InputDecoration(
                          labelText: serial
                              ? t('Roll serial', 'मतदाता क्रमांक')
                              : t('House number', 'मकान संख्या'),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp('[0-9०-९]')),
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: (v) => number = v,
                        validator: (v) => slipNumber(v ?? '') == null
                            ? t('Enter a number', 'संख्या लिखें')
                            : null,
                      ),
                      if (error != null)
                        Text(error!, style: const TextStyle(color: rust)),
                      if (loading) const LinearProgressIndicator(),
                    ],
                  ),
                ),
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
        if (record == null)
          FilledButton(
            onPressed: loading ? null : search,
            child: Text(t('Search roll', 'सूची में खोजें')),
          )
        else
          for (final action in [
            ('saveImage', t('Save', 'सहेजें')),
            ('printImage', t('Print', 'प्रिंट')),
          ])
            TextButton(
              onPressed: () => exportSlip(context, boundary, action.$1),
              child: Text(action.$2),
            ),
      ],
    );
  }
}
