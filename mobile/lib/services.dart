part of 'main.dart';

Future<void> showWardMap(BuildContext context, int ward) {
  final w = wardDirectory.firstWhere((row) => row['id'] == ward);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('${t('Ward', 'वार्ड')} $ward'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t(w['villageEn'], w['villageHi']),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(t(w['boundaryEn'], w['boundaryHi'])),
            const Divider(),
            Text(
              t('Polling station', 'मतदान केंद्र'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(t(w['stationEn'], w['stationHi'])),
            const Divider(),
            Text("${t('Registered voters', 'पंजीकृत मतदाता')} · ${w['total']}"),
            Text(
              "${t('Men', 'पुरुष')} ${w['male']} · ${t('Women', 'महिला')} ${w['female']} · ${t('Other', 'अन्य')} ${w['other']}",
            ),
            const SizedBox(height: 12),
            InteractiveViewer(
              maxScale: 5,
              child: Image.asset(
                'assets/ward-maps/ward-$ward.jpg',
                fit: BoxFit.contain,
                semanticLabel:
                    '${t('Hand-drawn map', 'हाथ से बनाया गया नक्शा')} · ${t('Ward', 'वार्ड')} $ward',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t(
                'Hand-drawn ward map from the 2026 Rajasthan Panchayat electoral-roll booklet. It is not a surveyed or GPS boundary.',
                'राजस्थान पंचायत की 2026 मतदाता सूची में दिया गया हाथ से बना वार्ड नक्शा। यह सर्वेक्षित या GPS सीमा नहीं है।',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Close', 'बंद करें')),
        ),
      ],
    ),
  );
}

Future<RowData?> fields(
  BuildContext context,
  String title,
  Map<String, String> names, {
  bool photo = false,
  bool completed = false,
  String? reviewPhoto,
  RowData initial = const {},
}) async {
  final data = <String, dynamic>{...initial};

  String? image, error;
  bool publish = false;
  return showDialog<RowData>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in names.keys)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  initialValue: data[k],
                  obscureText: k == 'password',
                  autofillHints: k == 'password'
                      ? const [AutofillHints.password]
                      : null,
                  autocorrect: k != 'password',
                  enableSuggestions: k != 'password',
                  readOnly: k == 'due' || k == 'date',
                  key: ValueKey(
                    '$k-${k == 'due' || k == 'date' ? data[k] : ''}',
                  ),
                  onTap: k != 'due' && k != 'date'
                      ? null
                      : () async {
                          final now = DateTime.now();
                          final chosen = await showDatePicker(
                            context: c,
                            initialDate: completed
                                ? DateTime.tryParse(data[k] ?? '') ?? now
                                : now,
                            firstDate: now,
                            lastDate: completed ? now : DateTime(now.year + 5, 12, 31),
                          );
                          if (chosen != null && c.mounted)
                            update(
                              () => data[k] = chosen
                                  .toIso8601String()
                                  .substring(0, 10),
                            );
                        },
                  maxLines: k == 'publicDescription'
                      ? 6
                      : (k == 'detail' || k == 'note' ? 3 : 1),
                  maxLength: k == 'publicDescription' ? 2000 : null,
                  decoration: InputDecoration(labelText: names[k]),
                  onChanged: (v) => data[k] = k == 'password' ? v : v.trim(),
                ),
              ),
            if (reviewPhoto != null) ...[
              PublicPhoto(reviewPhoto, type: 'original'),
              CheckboxListTile(
                value: data['showPhoto'] == true,
                onChanged: (v) => update(() => data['showPhoto'] = v),
                title: Text(
                  t(
                    'Checked for faces, plates and addresses. Publish photo.',
                    'चेहरे, नंबर और पते जाँच लिए। फ़ोटो प्रकाशित करें।',
                  ),
                ),
              ),
            ],
            if (photo) ...[
              TextButton(
                onPressed: () async {
                  try {
                    final bytes = await pick();
                    if (c.mounted && bytes != null)
                      update(() {
                        image = bytes;
                        publish = false;
                      });
                  } catch (e) {
                    if (c.mounted) update(() => error = 'Image unavailable');
                  }
                },
                child: Text(
                  t('Add required repair photo', 'समाधान की फ़ोटो अनिवार्य है'),
                ),
              ),
              if (image != null) ...[
                Image.memory(base64Decode(image!), height: 120),
                CheckboxListTile(
                  title: Text(
                    t(
                      'Reviewed for public display',
                      'सार्वजनिक फ़ोटो की समीक्षा की',
                    ),
                  ),
                  value: publish,
                  onChanged: (v) => update(() => publish = v!),
                ),
              ],
            ],
            if (error != null)
              Text(error!, style: const TextStyle(color: rust)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(t('Cancel', 'रद्द करें')),
          ),
          FilledButton(
            onPressed: () {
              if (names.containsKey('q') &&
                  (data['q'] as String? ?? '').length > 120) {
                update(
                  () => error = t(
                    'Use at most 120 characters',
                    'अधिकतम 120 अक्षर लिखें',
                  ),
                );
                return;
              }
              if (names.keys.any(
                    (k) =>
                        k != 'place' &&
                        k != 'due' &&
                        k != 'date' &&
                        (data[k] ?? '').isEmpty,
                  ) ||
                  photo && (image == null || !publish)) {
                update(
                  () => error = t(
                    'Complete the required fields',
                    'आवश्यक जानकारी भरें',
                  ),
                );
                return;
              }
              Navigator.pop(c, {
                ...data,
                if (image != null) ...{'photo': image, 'publish': true},
              });
            },
            child: Text(t('Continue', 'आगे')),
          ),
        ],
      ),
    ),
  );
}

class Services extends StatefulWidget {
  final bool admin;
  final VoidCallback access;
  final String? initial;
  final ValueChanged<String> onSelect;
  final VoidCallback back;
  final GlobalKey<_RollLookupState>? voterKey;
  final ValueChanged<int> openWard;
  const Services(
    this.admin,
    this.access, {
    this.initial,
    required this.onSelect,
    required this.back,
    this.voterKey,
    required this.openWard,
    super.key,
  });
  @override
  State<Services> createState() => _Services();
}

// Replace a paginated view atomically. A failed page leaves all old rows intact.
Future<({List rows, int next, bool more, RowData first})> _pages(
  String action,
  RowData fields,
  int offset,
  int depth,
  bool Function() current,
) async {
  final rows = [];
  RowData? first;
  bool more;
  do {
    final data = await api.call(action, {...fields, 'offset': offset});
    first ??= data;
    final page = data['items'] as List;
    rows.addAll(page);
    offset += page.length;
    more = page.length == 30;
  } while (more && offset < depth && current());
  return (rows: rows, next: offset, more: more, first: first);
}

class _Services extends State<Services> {
  final boardKey = GlobalKey<_Board>();
  Future<void> refreshVisible() async {
    final k = kind;
    if (busy || k == null || k == 'about' || k == 'voter') return;
    if (k == 'blood' || k == 'lost') {
      await boardKey.currentState?.refreshVisible();
    } else {
      await load(k, background: true);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) load(widget.initial!);
  }

  String? kind;
  List items = [];
  bool busy = false;
  bool? failedAppend;
  String wardQuery = "";
  List locations = [];
  bool more = false;
  final options = {
    'about': Icons.info_outline,
    'queue': Icons.assignment_outlined,
    'assist': Icons.add_circle_outline,
    'addSlip': Icons.person_add_alt_1_outlined,
    'work': Icons.task_alt,
    'notice': Icons.campaign_outlined,
    'voter': Icons.how_to_vote_outlined,
    'blood': Icons.bloodtype_outlined,
    'contact': Icons.phone_outlined,
    'area': Icons.map_outlined,
    'office': Icons.business_outlined,
    'lost': Icons.search,
    'event': Icons.event_outlined,
    'scheme': Icons.account_balance_outlined,
  };
  String title(String k) => switch (k) {
    'work' => t('Completed work', 'पूरे हुए काम'),
    'about' => t('About Aapna Gaon', 'अपना गाँव के बारे में'),
    'queue' => t('Review complaints', 'शिकायतों की जाँच'),
    'assist' => t('Report for a resident', 'किसी की ओर से शिकायत'),
    'addSlip' => t('Add slip', 'पर्ची जोड़ें'),
    'contact' => t('Important & emergency numbers', 'ज़रूरी व आपातकालीन नंबर'),
    'area' => t('Wards & localities', 'वार्ड और मोहल्ले'),
    'office' => t('Public offices & facilities', 'कार्यालय और सुविधाएँ'),
    'lost' => t('Lost & found', 'खोया पाया'),
    'event' => t('Village events & meetings', 'कार्यक्रम और ग्राम सभा'),
    'scheme' => t('Government schemes', 'सरकारी योजनाएँ'),
    'voter' => t('Voter slips', 'मतदाता पर्ची'),
    'blood' => t('Blood donors & requests', 'रक्तदाता और ज़रूरत'),
    _ => t('Announcements', 'सूचनाएँ'),
  };
  int requestId = 0, nextOffset = 0;

  void leaveSection() {
    ++requestId;
    setState(() {
      kind = null;
      busy = more = false;
      items = [];
      locations = [];
      nextOffset = 0;
    });
  }

  Future<void> load(
    String k, {
    bool append = false,
    bool background = false,
  }) async {
    if (append && (busy || !more || kind != k)) return;
    final request = ++requestId;
    final offset = append ? nextOffset : 0;
    final separate = ['lost', 'blood', 'voter', 'about'].contains(k);
    setState(() {
      if (kind != k) {
        failedAppend = null;
        items = [];
        locations = [];
        more = false;
        nextOffset = 0;
      }
      if (kind != k) wardQuery = "";
      kind = k;
      busy = !separate;
    });
    if (separate) return;
    bool current() => mounted && request == requestId && kind == k;
    try {
      final res = await _pages(
        'village',
        {'kind': k},
        offset,
        nextOffset,
        current,
      );
      if (!current()) return;
      final wards = k == 'area' ? (await api.call('localities'))['items'] : [];
      if (!current()) return;
      final page = res.rows;
      final seen = <dynamic>{};
      setState(() {
        items = [
          for (final row in [if (append) ...items, ...page])
            if (seen.add(row['id'])) row,
        ];
        failedAppend = null;
        nextOffset = res.next;
        more = res.more;
        locations = wards;
      });
    } catch (e) {
      if (current()) setState(() => failedAppend = append);
    } finally {
      if (current()) setState(() => busy = false);
    }
  }

  Future<void> edit(String k, {RowData? post, bool withdraw = false}) async {
    final d = withdraw
        ? post
        : await fields(
            context,
            title(k),
            {
              'title': t('Title', 'शीर्षक'),
              if (k == 'work')
                'date': t('Completion date', 'काम पूरा होने की तारीख'),
              if (k == 'event')
                'date': t(
                  'Event date (optional)',
                  'कार्यक्रम की तारीख (वैकल्पिक)',
                ),
              'detail': k == 'contact'
                  ? t('Phone number, digits only', 'फ़ोन नंबर, केवल अंक')
                  : t('Public details', 'सार्वजनिक जानकारी'),
            },
            completed: k == 'work',
            initial: post == null
                ? {if (k == 'work') 'date': DateTime.now().toIso8601String().substring(0, 10)}
                : {
                    'title': post['title'],
                    'detail': post['detail'],
                    if ((k == 'event' || k == 'work') && post['date'] != null)
                      'date': post['date'],
                  },
          );
    if (d == null || !mounted) return;
    if (k == 'notice' || withdraw) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            withdraw
                ? (k == 'notice'
                      ? t('Withdraw announcement?', 'सूचना हटाएँ?')
                      : t('Remove this entry?', 'यह जानकारी हटाएँ?'))
                : t('Review announcement', 'सूचना जाँचें'),
          ),
          content: SingleChildScrollView(
            child: PublishedText(
              "${d['title']}\n\n${d['detail']}",
              hindi: hi,
              allowOriginal: true,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(
                withdraw
                    ? t('Withdraw', 'हटाएँ')
                    : t('Publish', 'प्रकाशित करें'),
              ),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      if (post == null) {
        await api.call('publish', {'kind': k, ...d});
      } else {
        await api.call(withdraw ? 'withdrawNotice' : 'editNotice', {
          'id': post['id'],
          'kind': k,
          if (!withdraw) ...d,
        });
      }
      if (mounted && kind == k) load(k);
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = kind;
    if (k == null)
      return SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.admin
                  ? t('Admin dashboard', 'प्रशासक डैशबोर्ड')
                  : t('Village services', 'गाँव की सेवाएँ'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 25),
            ),
            const SizedBox(height: 16),
            for (final group
                in widget.admin
                    ? [
                        (t('Complaints', 'शिकायतें'), ['queue', 'assist']),
                        (
                          t('Publish & update', 'प्रकाशित करें और बदलें'),
                          [
                            'work',
                            'notice',
                            'event',
                            'scheme',
                            'office',
                            'contact',
                            'area',
                          ],
                        ),
                        (
                          t('Community moderation', 'सामुदायिक सहायता'),
                          ['blood', 'lost'],
                        ),
                        (
                          t('Voter slips', 'मतदाता पर्ची'),
                          ['addSlip', 'voter'],
                        ),
                      ]
                    : [
                        (
                          t('Help & contacts', 'मदद और संपर्क'),
                          ['blood', 'contact', 'lost'],
                        ),
                        (
                          t('Village life', 'गाँव की जानकारी'),
                          ['notice', 'work', 'event', 'area', 'office', 'about'],
                        ),
                        (
                          t('Services & documents', 'सेवाएँ और दस्तावेज़'),
                          ['scheme', 'voter'],
                        ),
                      ]) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
                child: Text(
                  group.$1,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Material(
                color: canvas,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  children: [
                    for (final key in group.$2) ...[
                      if (key != group.$2.first)
                        const Divider(indent: 74, height: 1, color: line),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        leading: ServiceIcon(key, options[key]!),
                        title: Text(
                          title(key),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          size: 21,
                          color: muted,
                        ),
                        onTap: () {
                          if (widget.admin && key == 'addSlip') {
                            showDialog<void>(
                              context: context,
                              builder: (_) => const AddVoterSlip(),
                            );
                          } else {
                            widget.onSelect(key);
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (widget.admin)
              ListTile(
                leading: const Icon(Icons.lock_outline, color: rust),
                title: Text(t('Change password', 'पासवर्ड बदलें')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const _ChangePassword(),
                ),
              ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: widget.access,
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: Text(
                widget.admin
                    ? t('Sign out', 'लॉग आउट')
                    : t('Admin sign in', 'प्रशासक लॉगिन'),
              ),
            ),
          ],
        ),
      );
    final back = widget.back;
    if (k == 'about') return _About(back);
    if (k == 'voter') return RollLookup(back: back, key: widget.voterKey);
    if (k == 'blood' || k == 'lost')
      return Board(k, widget.admin, back, key: boardKey);
    return RefreshIndicator(
      onRefresh: () => load(k),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              BackButton(onPressed: back),
              Expanded(
                child: Text(
                  title(k),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 21,
                  ),
                ),
              ),
            ],
          ),
          if (k == 'notice')
            Text(
              t(
                'Village news, water supply and electricity updates',
                'गाँव की खबरें, जल आपूर्ति और बिजली की सूचनाएँ',
              ),
            ),
          if (k == 'work')
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                widget.admin
                    ? t(
                        'Resolved reports appear automatically. Add only work without a report.',
                        'हल की गई शिकायतें अपने आप दिखती हैं। सिर्फ़ वही काम जोड़ें जिसकी शिकायत दर्ज नहीं हुई थी।',
                      )
                    : t(
                        'Completed Panchayat work and resolved public reports, newest first.',
                        'पंचायत के पूरे हुए काम और हल की गई सार्वजनिक शिकायतें। सबसे नए काम पहले दिखते हैं।',
                      ),
              ),
            ),
          if (widget.admin && k != 'area')
            FilledButton(
              onPressed: () => edit(k),
              child: Text(k == 'work'
                  ? t('Add completed work', 'पूरा हुआ काम जोड़ें')
                  : t('Publish', 'प्रकाशित करें')),
            ),
          if (k == 'contact')
            for (final line in [
              ('112', t('Emergency', 'आपातकालीन सहायता')),
              ('108', t('Emergency services', 'आपातकालीन सेवाएँ')),
              ('102', t('Ambulance', 'एम्बुलेंस')),
              ('100', t('Police', 'पुलिस')),
              ('101', t('Fire brigade', 'दमकल')),
              ('1098', t('Child helpline', 'बाल सहायता')),
              ('1090', t('Women & senior citizens', 'महिला और वरिष्ठ नागरिक')),
              ('181', t('Rajasthan Sampark', 'राजस्थान संपर्क')),
              ('1962', t('Mobile veterinary unit', 'चल पशु चिकित्सा सेवा')),
            ])
              Card(
                color: Colors.white,
                child: ListTile(
                  leading: const Icon(Icons.phone_outlined, color: rust),
                  title: Text(line.$2),
                  trailing: Text(
                    line.$1,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onTap: () async {
                    try {
                      await device.invokeMethod('dial', line.$1);
                    } catch (_) {
                      if (context.mounted)
                        message(
                          context,
                          t('Dialer unavailable', 'डायलर उपलब्ध नहीं'),
                        );
                    }
                  },
                ),
              ),
          if (k == 'area') ...[
            Text(
              t(
                'Dhindha · 9 wards · 2,611 registered voters',
                'ढीण्ढा · 9 वार्ड · 2,611 पंजीकृत मतदाता',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              t(
                'Panchayat electoral roll · 7 October 2026',
                'पंचायत मतदाता सूची · 7 अक्टूबर 2026',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: wardQuery,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: t(
                  'Ward number or locality',
                  'वार्ड संख्या या मोहल्ला',
                ),
              ),
              onChanged: (v) => setState(() => wardQuery = v),
            ),
            if (!wardDirectory.any((w) => matchesWard(w, wardQuery)))
              Text(t('No matching ward', 'कोई वार्ड नहीं मिला')),
            for (final w in wardDirectory.where(
              (w) => matchesWard(w, wardQuery),
            ))
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: Text("${t('Ward', 'वार्ड')} ${w['id']}"),
                subtitle: Text(
                  [
                    t(w['villageEn'], w['villageHi']),
                    t(w['boundaryEn'], w['boundaryHi']),
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showWardMap(context, w['id']),
              ),
            const Divider(),
            Text(
              t('Complaint localities', 'शिकायत के क्षेत्र'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          if (k == 'area')
            for (final w in locations)
              ListTile(
                subtitle: !widget.admin
                    ? null
                    : Text(
                        '${w["total"]} ${t("reports", "शिकायतें")} · ${w["pending"]} ${t("pending", "बाक़ी")}',
                      ),
                onTap: widget.admin ? null : () => widget.openWard(w["id"]),
                trailing: widget.admin ? null : const Icon(Icons.chevron_right),
                leading: const Icon(Icons.location_on_outlined),
                title: Text(village(w['name'])),
              ),
          if (failedAppend != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                items.isEmpty && locations.isEmpty
                    ? t(
                        'Could not load this service.',
                        'सेवा की जानकारी नहीं मिली।',
                      )
                    : t(
                        'Update failed. Showing earlier results.',
                        'नई जानकारी नहीं मिली। पुराने नतीजे दिख रहे हैं।',
                      ),
              ),
              trailing: TextButton(
                onPressed: busy ? null : () => load(k, append: failedAppend!),
                child: Text(t('Retry', 'फिर कोशिश करें')),
              ),
            ),
          if (busy && items.isEmpty)
            const LinearProgressIndicator()
          else if (failedAppend == null &&
              items.isEmpty &&
              k != "contact" &&
              k != "area")
            Padding(
              padding: const EdgeInsets.all(30),
              child: Text(
                k == 'work'
                    ? t('No completed work yet', 'अभी कोई काम पूरा नहीं हुआ है')
                    : t('No entries yet', 'अभी कोई जानकारी नहीं'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final x in items)
            Card(
              color: Colors.white,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (k == 'work')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          x['kind'] == 'resolution'
                              ? "${t('Resolved', 'हल हुई')} · ${x['ref']} · ${village(x['village'])}"
                              : t('Panchayat work', 'पंचायत का काम'),
                          style: const TextStyle(color: pine, fontWeight: FontWeight.bold),
                        ),
                      ),
                    PublishedText(
                      x['title'] ?? label(x['category'] ?? x['kind']),
                      hindi: hi,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    if (k == 'contact')
                      TextButton.icon(
                        icon: const Icon(Icons.call),
                        label: Text(x['detail']),
                        onPressed: () async {
                          try {
                            await device.invokeMethod('dial', x['detail']);
                          } catch (_) {
                            if (context.mounted)
                              message(
                                context,
                                t('Dialer unavailable', 'कॉल उपलब्ध नहीं'),
                              );
                          }
                        },
                      )
                    else
                      PublishedText(
                        x['detail'],
                        hindi: hi,
                        selectable: true,
                        allowOriginal: true,
                      ),
                    if (x['date'] != null) Text(x['date']),
                    if (widget.admin && x['kind'] != 'resolution')
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () => edit(k, post: x),
                            child: Text(t('Edit', 'बदलें')),
                          ),
                          TextButton(
                            onPressed: () => edit(k, post: x, withdraw: true),
                            child: Text(t('Withdraw', 'हटाएँ')),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          if (more && !busy)
            TextButton(
              onPressed: () => load(k, append: true),
              child: Text(t('More', 'और')),
            ),
        ],
      ),
    );
  }
}
