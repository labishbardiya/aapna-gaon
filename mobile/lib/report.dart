part of 'main.dart';

Future<String?> pick([String source = "photo"]) async {
  final bytes = await device.invokeMethod<Uint8List>(source);
  if (bytes == null) return null;
  if (bytes.length > 380000)
    throw t('Choose a smaller photo', 'छोटी फ़ोटो चुनें');
  return base64Encode(bytes);
}

class Report extends StatefulWidget {
  final List wards, cats;
  final bool assisted;
  final String slot;
  const Report(this.wards, this.cats, this.assisted, this.slot, {super.key});
  @override
  State<Report> createState() => _Report();
}

class _Report extends State<Report> {
  final description = TextEditingController(),
      landmark = TextEditingController();
  late int ward;
  late String category;
  String? image;
  String key = uuid();
  String? pendingKey;
  bool contactEdited = false;
  Timer? timer;
  int revision = 0;
  String caller = '', callback = '';
  bool consent = false;
  bool busy = false, finished = false, supporting = false;
  List matches = [];
  bool matchFailed = false;
  String get slot => widget.slot;
  bool queued = false;
  @override
  void initState() {
    super.initState();
    final draft = api.read(slot);
    queued = draft['queued'] == true;
    pendingKey = draft['pendingKey'] as String?;
    contactEdited = draft['contactEdited'] == true;
    final id = draft['ward'] ?? api.read('location')['ward'];
    ward = widget.wards.any((w) => w['id'] == id)
        ? id
        : widget.wards.first['id'];
    category = draft['category'] ?? 'water';
    description.text = draft['description'] ?? '';
    landmark.text = draft['landmark'] ?? '';
    image = draft['photo'];
    consent = draft['sharePhoto'] == true;
    if (draft['key'] != null) key = draft['key'];
    previous = jsonEncode([
      ward,
      category,
      description.text.trim(),
      landmark.text.trim(),
      image,
      consent,
    ]);
    description.addListener(changed);
    landmark.addListener(changed);
    suggest();
  }

  RowData get values => {
    'ward': ward,
    'category': category,
    'landmark': landmark.text.trim(),
    'description': description.text.trim(),
    'key': key,
    if (callback.trim().isNotEmpty) 'callback': callback.trim(),
    if (caller.trim().isNotEmpty) 'caller': caller.trim(),
    if (image != null) ...{'photo': image, 'sharePhoto': consent},
  };
  String previous = '';
  String? get suggestion {
    final text = description.text.toLowerCase();
    for (final entry in const {
      'drainage': 'नाली|drain|nali',
      'streetlights': 'लाइट|streetlight|बत्ती',
      'roads': 'road|सड़क|गड्ढ|sadak',
      'waste': 'कचरा|garbage|kachra',
      'water': 'जल|पानी|paani|water|pipe|नल',
      'education': 'शिक्षा|education',
      'stray-animals': 'आवारा|stray',
      'mosquito-control': 'मच्छर|mosquito',
    }.entries) {
      if (RegExp(entry.value).hasMatch(text)) return entry.key;
    }
    return null;
  }

  void changed() {
    if (mounted) setState(() {});
    final current = jsonEncode([
      ward,
      category,
      description.text.trim(),
      landmark.text.trim(),
      image,
      consent,
    ]);
    if (previous == current) return;
    previous = current;
    key = uuid();
    save();
    suggest();
  }

  void save() {
    if (!finished) {
      api.saveDraft(slot, {
        ...values,
        if (pendingKey != null) 'pendingKey': pendingKey,
        if (contactEdited) 'contactEdited': true,
      }, queued);
    }
  }

  void suggest() {
    timer?.cancel();
    final current = ++revision;
    if (matches.isNotEmpty || matchFailed) {
      setState(() {
        matches = [];
        matchFailed = false;
      });
    }
    if (description.text.trim().length < 3) return;
    timer = Timer(const Duration(milliseconds: 450), () async {
      try {
        final data = await api.call('match', {
          'ward': ward,
          'category': category,
          'text': description.text.trim(),
        });
        if (mounted && revision == current)
          setState(() => matches = data['items']);
      } catch (_) {
        if (mounted && revision == current) setState(() => matchFailed = true);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    description.dispose();
    landmark.dispose();
    super.dispose();
  }

  Future<bool> confirm(String title, String detail, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(detail)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  final problemKey = GlobalKey(), landmarkKey = GlobalKey();
  bool showErrors = false;

  bool validateReport() {
    final first = description.text.trim().isEmpty
        ? problemKey
        : landmark.text.trim().isEmpty
        ? landmarkKey
        : null;
    if (first == null) return true;
    setState(() => showErrors = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = first.currentContext;
      if (mounted && field != null)
        Scrollable.ensureVisible(field, alignment: .2);
    });
    return false;
  }

  Future<void> queue() async {
    if (!validateReport()) return;
    if (!await confirm(
          t('Queue this report?', 'रिपोर्ट कतार में रखें?'),
          t(
            'Review and send it when online. Callback details will not be saved.',
            'ऑनलाइन होने पर जाँचकर भेजें। संपर्क विवरण नहीं सहेजे जाएँगे।',
          ),
          t('Queue', 'कतार में रखें'),
        ) ||
        !mounted)
      return;
    queued = true;
    save();
    Navigator.pop(context);
  }

  Future<void> send([RowData? match]) async {
    final String? ticket = match?['ticket'];
    if (busy) return;
    if (ticket == null &&
        callback.trim().isNotEmpty &&
        !RegExp(r'^[0-9]{10}$').hasMatch(callback.trim())) {
      message(context, t('Enter a 10 digit number', '10 अंकों का नंबर भरें'));
      return;
    }
    if (ticket == null && !validateReport()) return;
    var discard = ticket == null;
    if (ticket != null) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(t('Support this issue?', 'इस समस्या का समर्थन करें?')),
          content: Text(
            t(
              'Your text and photo will not be submitted. What should happen to this draft after support is recorded?',
              'आपका विवरण और फ़ोटो नहीं भेजे जाएँगे। समर्थन दर्ज होने पर इस ड्राफ़्ट का क्या करें?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('Cancel', 'रद्द करें')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(
                t('Support and discard draft', 'समर्थन दें और ड्राफ़्ट हटाएँ'),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(
                t('Support and keep draft', 'समर्थन दें और ड्राफ़्ट रखें'),
              ),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      discard = choice;
    }
    setState(() {
      busy = true;
      supporting = ticket != null;
    });
    try {
      if (queued && ticket == null) {
        timer?.cancel();
        revision++;
        final data = await api.call('match', {
          'ward': ward,
          'category': category,
          'text': description.text.trim(),
        });
        if (!mounted) return;
        setState(() {
          matches = data['items'];
          matchFailed = false;
        });
        final proceed = await confirm(
          t('Send queued report?', 'कतार की रिपोर्ट भेजें?'),
          matches.isEmpty
              ? t(
                  'No similar reports found. Send now?',
                  'मिलती-जुलती रिपोर्ट नहीं मिली। अभी भेजें?',
                )
              : t(
                      'Similar reports found. Cancel to review and support one, or submit separately.',
                      'मिलती-जुलती रिपोर्ट मिलीं। समर्थन देने के लिए रद्द करें या अलग रिपोर्ट भेजें।',
                    ) +
                    '\n\n' +
                    matches.map((x) => x['description']).join('\n'),
          t('Submit report', 'रिपोर्ट भेजें'),
        );
        if (!mounted) return;
        if (!proceed) {
          setState(() => busy = false);
          return;
        }
      }
      RowData? receipt;
      if (pendingKey != null) {
        final prior = await api.call('receipt', {'key': pendingKey});
        if (!mounted) return;
        if (prior['ref'] != null) {
          if (key != pendingKey || contactEdited || ticket != null) {
            final proceed = await confirm(
              t('Earlier report received', 'पहली रिपोर्ट दर्ज हुई'),
              '${prior["ref"]}\n${t("Changes were not applied. Continue as a separate action?", "बदलाव दर्ज नहीं हुए। अलग से आगे बढ़ें?")}',
              t('Continue separately', 'अलग से आगे बढ़ें'),
            );
            if (!mounted) return;
            if (!proceed) {
              setState(() => busy = false);
              return;
            }
            key = uuid();
          } else {
            receipt = prior;
          }
        }
      }
      if (ticket == null && receipt == null) {
        pendingKey = key;
        contactEdited = false;
      }
      save();
      final result =
          receipt ??
          (ticket == null
              ? await api.call(widget.assisted ? 'assist' : 'file', values)
              : await api.call('support', {'ticket': ticket}));
      finished = true;
      if (discard) {
        api.removeDraft(slot);
      } else {
        // A retained copy must not be queued or reuse a previous submission.
        api.saveDraft(slot, {...values, 'key': uuid()}, false);
      }
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            ticket == null
                ? t('Report received', 'रिपोर्ट दर्ज हुई')
                : t('Support recorded', 'समर्थन दर्ज हुआ'),
          ),
          content: SelectableText(
            '${match?['ref'] ?? result['ref'] ?? ''}\n\n${t("See My issues on this device. A public link is available after approval.", "इसी फ़ोन पर मेरी रिपोर्ट में देखें। मंज़ूरी के बाद लिंक साझा कर सकते हैं।")}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('Done', 'ठीक')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is String
              ? e
              : t(
                  'Draft saved. Retry when online.',
                  'ड्राफ़्ट सहेजा गया। ऑनलाइन होने पर फिर कोशिश करें।',
                ),
        );
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.assisted
            ? t('Assisted report', 'सहायता से रिपोर्ट')
            : t('Report a problem', 'समस्या दर्ज करें'),
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: AbsorbPointer(
          absorbing: busy,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (queued)
                  ListTile(
                    title: Text(
                      t('Queued on this device', 'इस डिवाइस पर कतार में'),
                    ),
                    trailing: TextButton(
                      onPressed: () {
                        setState(() => queued = false);
                        save();
                      },
                      child: Text(t('Move to drafts', 'ड्राफ़्ट में रखें')),
                    ),
                  ),
                Text(
                  t('What happened?', 'क्या समस्या है?'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 21,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t(
                    'As you type, we check for similar reports. Keep personal details out.',
                    'लिखते समय मिलती-जुलती रिपोर्टें खोजी जाती हैं। निजी जानकारी न लिखें।',
                  ),
                  style: const TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: problemKey,
                  controller: description,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    labelText: t('Problem (required)', 'समस्या (अनिवार्य)'),
                    errorText: showErrors && description.text.trim().isEmpty
                        ? t('Describe the problem', 'समस्या लिखें')
                        : null,
                    hintText: t(
                      'For example, the hand pump near the school is broken.',
                      'जैसे, स्कूल के पास का हैंडपंप खराब है।',
                    ),
                    alignLabelWithHint: true,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.mic),
                    label: Text(t('Speak instead', 'बोलकर लिखें')),
                    onPressed: () async {
                      try {
                        final voice = await device.invokeMethod<String>(
                          'voice',
                          hi ? 'hi-IN' : 'en-IN',
                        );
                        if (mounted && voice != null)
                          description.text = '${description.text} $voice'
                              .trim();
                      } catch (_) {
                        if (context.mounted)
                          message(
                            context,
                            t(
                              'Voice input unavailable. Use your keyboard.',
                              'आवाज़ उपलब्ध नहीं है। कीबोर्ड का उपयोग करें।',
                            ),
                          );
                      }
                    },
                  ),
                ),
                if (suggestion != null && suggestion != category)
                  ActionChip(
                    label: Text(
                      '${t("Suggested", "सुझाव")} · ${label(suggestion!)}',
                    ),
                    onPressed: () {
                      setState(() => category = suggestion!);
                      changed();
                    },
                  ),
                if (matchFailed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      t(
                        'Could not check for similar reports.',
                        'मिलती शिकायतें नहीं जाँच पाए।',
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: suggest,
                      child: Text(t('Retry', 'फिर कोशिश करें')),
                    ),
                  ),
                if (matches.isNotEmpty) ...[
                  Text(
                    t('Already reported?', 'क्या यह वही समस्या है?'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  for (final x in matches)
                    Card(
                      color: peach,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (x['before'] == true)
                              PublicPhoto(
                                x['ticket'],
                                thumbnail: true,
                                key: ValueKey(x['ticket']),
                              ),
                            if (x['place'] != null)
                              PublishedText(x['place'], hindi: hi),
                            PublishedText(
                              x['description'],
                              hindi: hi,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${state(x)} · ${x["affected"]} ${t("affected", "प्रभावित")}',
                            ),
                            if (!widget.assisted &&
                                x['mine'] != true &&
                                x['supported'] != true)
                              FilledButton.tonal(
                                onPressed: () => send(x),
                                child: Text(
                                  t(
                                    'I have the same issue',
                                    'मेरी भी यही समस्या है',
                                  ),
                                ),
                              ),
                            if (x['ref'] != null) SelectableText(x['ref']),
                          ],
                        ),
                      ),
                    ),
                  Text(
                    t(
                      'Different problem? Continue below.',
                      'अलग समस्या है? नीचे जारी रखें।',
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  t('Category', 'श्रेणी'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final v in {...widget.cats.take(6), category})
                      ChoiceChip(
                        avatar: Icon(iconFor(v), size: 18, color: rust),
                        showCheckmark: false,
                        label: Text(label(v)),
                        selected: v == category,
                        onSelected: (_) {
                          setState(() => category = v);
                          changed();
                        },
                      ),
                    ActionChip(
                      label: Text(t('More', 'और')),
                      avatar: const Icon(Icons.expand_more, size: 18),
                      onPressed: () async {
                        final v = await showModalBottomSheet<String>(
                          context: context,
                          builder: (c) => SafeArea(
                            child: ListView(
                              children: [
                                for (final v in widget.cats)
                                  ListTile(
                                    leading: Icon(iconFor(v)),
                                    title: Text(label(v)),
                                    onTap: () => Navigator.pop(c, v),
                                  ),
                              ],
                            ),
                          ),
                        );
                        if (v != null && mounted) {
                          setState(() => category = v);
                          changed();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const SizedBox(height: 8),
                Text(
                  t('Location', 'स्थान'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: ward,
                  decoration: InputDecoration(
                    labelText: t('Village', 'गाँव'),
                    prefixIcon: const Icon(Icons.location_on_outlined),
                  ),
                  isExpanded: true,
                  items: [
                    for (final w in widget.wards)
                      DropdownMenuItem<int>(
                        value: w['id'],
                        child: Text(village(w['name'])),
                      ),
                  ],
                  onChanged: (v) {
                    setState(() => ward = v!);
                    api.save('location', {'ward': ward});
                    changed();
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  key: landmarkKey,
                  controller: landmark,
                  maxLength: 200,
                  decoration: InputDecoration(
                    labelText: t(
                      'Landmark (required)',
                      'पहचान स्थल (अनिवार्य)',
                    ),
                    errorText: showErrors && landmark.text.trim().isEmpty
                        ? t(
                            'Enter a nearby landmark',
                            'पास का पहचान स्थल लिखें',
                          )
                        : null,
                  ),
                ),
                if (image != null)
                  Image.memory(base64Decode(image!), height: 140),
                if (image == null)
                  Wrap(
                    spacing: 10,
                    children: [
                      for (final camera in [true, false])
                        OutlinedButton.icon(
                          icon: Icon(
                            camera
                                ? Icons.camera_alt_outlined
                                : Icons.photo_outlined,
                          ),
                          label: Text(
                            camera
                                ? t('Camera', 'कैमरा')
                                : t('Gallery', 'गैलरी'),
                          ),
                          onPressed: () async {
                            try {
                              final result = await pick(
                                camera ? 'camera' : 'photo',
                              );
                              if (mounted && result != null) {
                                image = result;
                                consent = false;
                                changed();
                              }
                            } catch (_) {
                              if (context.mounted)
                                message(
                                  context,
                                  t('Try another photo', 'दूसरी फ़ोटो चुनें'),
                                );
                            }
                          },
                        ),
                    ],
                  )
                else ...[
                  TextButton(
                    onPressed: () {
                      image = null;
                      consent = false;
                      changed();
                    },
                    child: Text(t('Remove photo', 'फ़ोटो हटाएँ')),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: consent,
                    onChanged: (v) {
                      consent = v == true;
                      changed();
                    },
                    title: Text(
                      t(
                        'Show this photo after review',
                        'समीक्षा के बाद फ़ोटो सबको दिखाएँ',
                      ),
                    ),
                    subtitle: Text(
                      t(
                        'Avoid faces and private addresses.',
                        'चेहरे और निजी पते न दिखाएँ।',
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    t(
                      'The description and a reviewed landmark may be public. Leave out personal details. Drafts stay on this device.',
                      'समीक्षा के बाद विवरण और पहचान स्थल दिख सकते हैं। निजी जानकारी न लिखें। ड्राफ़्ट इस डिवाइस पर रहता है।',
                    ),
                    style: const TextStyle(color: muted),
                  ),
                ),
                if (!queued)
                  ExpansionTile(
                    maintainState: true,
                    title: Text(
                      t(
                        'Private callback · optional',
                        'निजी संपर्क · वैकल्पिक',
                      ),
                    ),
                    children: [
                      TextField(
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: t('Name', 'नाम'),
                        ),
                        onChanged: (v) {
                          caller = v;
                          if (pendingKey == null) {
                            key = uuid();
                          } else {
                            contactEdited = true;
                          }
                          save();
                        },
                      ),
                      TextField(
                        maxLength: 10,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: t(
                            'Mobile for admin only',
                            'केवल व्यवस्थापक के लिए मोबाइल',
                          ),
                        ),
                        onChanged: (v) {
                          callback = v;
                          if (pendingKey == null) {
                            key = uuid();
                          } else {
                            contactEdited = true;
                          }
                          save();
                        },
                      ),
                    ],
                  ),
                ExpansionTile(
                  title: Text(
                    t('Which office can help?', 'किस विभाग से संपर्क करें?'),
                  ),
                  children: [
                    Text(
                      t(
                        'Power faults and bills: electricity office. Land records: Tehsil. Certificates: e-Mitra. This register does not file an official government complaint.',
                        'बिजली फ़ॉल्ट और बिल के लिए बिजली विभाग, ज़मीन के रिकॉर्ड के लिए तहसील, प्रमाण पत्र के लिए ई-मित्र। यहाँ दर्ज शिकायत सरकारी पोर्टल पर नहीं भेजी जाती।',
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        try {
                          await device.invokeMethod('dial', '181');
                        } catch (_) {
                          if (context.mounted)
                            message(
                              context,
                              t('Dialer unavailable', 'डायलर उपलब्ध नहीं'),
                            );
                        }
                      },
                      child: Text(
                        t('Rajasthan Sampark · 181', 'राजस्थान संपर्क · 181'),
                      ),
                    ),
                  ],
                ),
                FilledButton(
                  onPressed: busy ? null : () => send(),
                  child: busy && ModalRoute.isCurrentOf(context) == true
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  supporting
                                      ? t(
                                          'Recording support…',
                                          'समर्थन दर्ज हो रहा है…',
                                        )
                                      : t(
                                          'Submitting report…',
                                          'रिपोर्ट भेजी जा रही है…',
                                        ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Text(
                          queued
                              ? t('Review and send', 'जाँचें और भेजें')
                              : t('Submit report', 'रिपोर्ट भेजें'),
                        ),
                ),
                if (!widget.assisted && !queued)
                  OutlinedButton.icon(
                    onPressed: queue,
                    icon: const Icon(Icons.outbox_outlined),
                    label: Text(
                      t('Queue for later', 'बाद में भेजने के लिए रखें'),
                    ),
                  ),
                TextButton(
                  onPressed: () async {
                    if (!await confirm(
                          t('Discard draft?', 'ड्राफ़्ट हटाएँ?'),
                          t(
                            'Only this report will be removed.',
                            'केवल यह रिपोर्ट हटेगी।',
                          ),
                          t('Discard', 'हटाएँ'),
                        ) ||
                        !context.mounted)
                      return;
                    finished = true;
                    api.removeDraft(slot);
                    Navigator.pop(context);
                  },
                  child: Text(t('Discard draft', 'ड्राफ़्ट हटाएँ')),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
