part of 'main.dart';

const groups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
String boardLabel(String kind) => switch (kind) {
  'lost' => t('Lost', 'खोया'),
  'found' => t('Found', 'मिला'),
  'need' => t('Request blood', 'खून की ज़रूरत'),
  'donor' => t('Become a donor', 'रक्तदाता बनें'),
  _ => t('All', 'सभी'),
};

class Board extends StatefulWidget {
  final String section;
  final bool admin;
  final VoidCallback back;
  const Board(this.section, this.admin, this.back, {super.key});
  @override
  State<Board> createState() => _Board();
}

class _Board extends State<Board> {
  bool get blood => widget.section == 'blood';
  List items = [], counts = [], legacy = [];
  String filter = 'all';
  bool busy = false, more = false;
  bool loaded = false;
  bool? failedAppend;
  Timer? expiryTimer;
  @override
  void dispose() {
    expiryTimer?.cancel();
    super.dispose();
  }

  void expire() {
    expiryTimer?.cancel();
    final now = DateTime.now();
    items.removeWhere(
      (x) => x['expires'] != null && !DateTime.parse(x['expires']).isAfter(now),
    );
    final dates =
        items
            .where((x) => x['expires'] != null)
            .map((x) => DateTime.parse(x['expires']))
            .toList()
          ..sort();
    if (dates.isNotEmpty)
      expiryTimer = Timer(dates.first.difference(now), () => setState(expire));
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  int generation = 0, nextOffset = 0;
  Future<void> refreshVisible() async {
    if (!busy) await load(false, true);
  }

  Future<void> load([bool append = false, bool background = false]) async {
    if (append && busy) return;
    final request = ++generation;
    bool current() => mounted && generation == request;
    setState(() => busy = true);
    try {
      final page = await _pages(
        widget.admin ? 'boardAdmin' : 'board',
        {'section': widget.section},
        append ? nextOffset : 0,
        nextOffset,
        current,
      );
      if (!current()) return;
      final old = blood || append
          ? legacy
          : (await api.call('village', {'kind': 'lost'}))['items'];
      if (!current()) return;
      final seen = <dynamic>{};
      setState(() {
        items = [
          for (final row in [if (append) ...items, ...page.rows])
            if (seen.add(row['id'])) row,
        ];
        failedAppend = null;
        loaded = true;
        counts = page.first['counts'];
        nextOffset = page.next;
        more = page.more;
        legacy = old;
        if (blood) expire();
      });
    } catch (e) {
      if (current()) setState(() => failedAppend = append);
    } finally {
      if (current()) setState(() => busy = false);
    }
  }

  bool exchanging = false;
  Future<void> exchange(String action, RowData request, [dynamic offer]) async {
    if (exchanging) return;
    exchanging = true;
    try {
      final data = <String, dynamic>{
        'id': request['id'],
        if (offer != null) 'offer': offer['id'],
      };
      if (action == 'matchContact') {
        final reply = await api.call(action, data);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('Private contact', 'निजी संपर्क')),
            content: Text(reply['phone']),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(t('Close', 'बंद करें')),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  try {
                    await device.invokeMethod('dial', reply['phone']);
                  } catch (_) {
                    if (mounted)
                      message(
                        context,
                        t('Dialer unavailable', 'डायलर उपलब्ध नहीं'),
                      );
                  }
                },
                child: Text(t('Call', 'फ़ोन करें')),
              ),
            ],
          ),
        );
        return;
      }
      final volunteer = action == 'offerBlood';
      final withdraw = action == 'withdrawOffer';
      final share = action == 'shareOffer';
      final form = GlobalKey<FormState>();
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(
            '${request["title"]} · ${whenPosted(request["created"])}',
          ),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (volunteer)
                  TextFormField(
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    decoration: InputDecoration(
                      labelText: t('Your mobile number', 'आपका मोबाइल नंबर'),
                    ),
                    validator: (v) =>
                        RegExp(r'^[0-9]{10}$').hasMatch(v?.trim() ?? '')
                        ? null
                        : t('Enter 10 digits', '10 अंक दर्ज करें'),
                    onSaved: (v) => data['phone'] = v!.trim(),
                  ),
                Text(
                  withdraw
                      ? t(
                          'Stop sharing this contact? Numbers already viewed cannot be recalled.',
                          'संपर्क हटाएँ? पहले देखे गए नंबर वापस नहीं लिए जा सकते।',
                        )
                      : share
                      ? t(
                          'Share both numbers with this pair only?',
                          'दोनों नंबर केवल इन दोनों को दिखाएँ?',
                        )
                      : volunteer
                      ? t(
                          'Notify the requester now. I agree to let an admin exchange our numbers after the requester agrees.',
                          'अभी सूचना भेजें। अनुरोधकर्ता की सहमति के बाद व्यवस्थापक हम दोनों के नंबर साझा कर सकते हैं।',
                        )
                      : t(
                          'I agree to let an admin exchange my number with this volunteer.',
                          'मैं इस रक्तदाता के साथ अपना नंबर साझा करने की अनुमति देता हूँ।',
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                form.currentState!.save();
                Navigator.pop(ctx, true);
              },
              child: Text(
                withdraw
                    ? t('Remove', 'हटाएँ')
                    : share
                    ? t('Share', 'साझा करें')
                    : t('I agree', 'सहमत हूँ'),
              ),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
      if (!withdraw && !share) data['consent'] = true;
      await api.call(action, data);
      if (mounted) await load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      exchanging = false;
    }
  }

  Widget matches(RowData x) {
    final offers = x['offers'] as List? ?? [];
    final mine = x['mine'] == true;
    if (offers.isEmpty && !mine && !widget.admin) {
      return FilledButton(
        onPressed: () => exchange('offerBlood', x),
        child: Text(t('I can donate', 'मैं रक्तदान कर सकता हूँ')),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final o in offers) ...[
          const Divider(),
          Text(
            widget.admin
                ? "${t('Volunteer', 'रक्तदाता')} · ${o['phone']}"
                : mine
                ? t('A volunteer is ready', 'एक रक्तदाता तैयार है')
                : t('You offered to donate', 'आपने रक्तदान की पेशकश की है'),
          ),
          if (o['shared'] == true)
            if (widget.admin)
              Text(t('Numbers shared', 'नंबर साझा किए गए'))
            else
              TextButton(
                onPressed: () => exchange('matchContact', x, o),
                child: Text(t('View phone number', 'फ़ोन नंबर देखें')),
              )
          else if (o['accepted'] == true)
            if (widget.admin)
              FilledButton(
                onPressed: () => exchange('shareOffer', x, o),
                child: Text(t('Share both numbers', 'दोनों नंबर साझा करें')),
              )
            else
              Text(t('Waiting for admin', 'व्यवस्थापक की मंज़ूरी बाकी है'))
          else if (mine && !widget.admin)
            FilledButton(
              onPressed: () => exchange('acceptOffer', x, o),
              child: Text(t('Allow number exchange', 'नंबर साझा करने दें')),
            )
          else
            Text(t('Waiting for requester', 'अनुरोधकर्ता की सहमति बाकी है')),
          if (!widget.admin)
            TextButton(
              onPressed: () => exchange('withdrawOffer', x, o),
              child: Text(
                mine
                    ? t('Decline volunteer', 'प्रस्ताव हटाएँ')
                    : t('Withdraw offer', 'प्रस्ताव वापस लें'),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> change(RowData x, bool publish) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          publish
              ? t('Approve this entry?', 'मंज़ूरी दें?')
              : t('Remove entry and contact?', 'जानकारी और संपर्क हटाएँ?'),
        ),
        content: Text(
          publish
              ? (blood
                    ? t(
                        'Verify consent before contacting or connecting anyone.',
                        'संपर्क से पहले अनुमति की पुष्टि करें।',
                      )
                    : t(
                        'Check the description, place and photo for personal details.',
                        'विवरण, जगह और फ़ोटो में निजी जानकारी जाँचें।',
                      ))
              : t('This cannot be undone.', 'इसे वापस नहीं ला सकेंगे।'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Cancel', 'रद्द करें')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Confirm', 'पुष्टि करें')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.call(widget.admin ? 'moderateEntry' : 'withdrawEntry', {
        'id': x['id'],
        'state': publish ? 'active' : 'closed',
      });
      if (mounted) load();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> add(String k) async {
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EntryForm(k)),
    );
    if (mounted && done == true) {
      message(
        context,
        k == 'need'
            ? t(
                'Published in the village feed',
                'गाँव की फ़ीड में प्रकाशित किया गया',
              )
            : t('Sent for review', 'समीक्षा के लिए भेजा गया'),
      );
      load();
    }
  }

  String? selectedGroup;
  static const green = Color(0xff175744);
  static const red = Color(0xffae3035);
  static const heading = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);

  void selectTab(String kind) => setState(() {
    filter = kind;
    selectedGroup = null;
  });

  Widget summary(IconData icon, Color color, String value, String label) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xffdedad7)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: heading),
                  Text(label, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget groupButton(String group, int count) {
    final selected = selectedGroup == group;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? const Color(0xffffeeee) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? red : const Color(0xffece7e4)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (selected) {
              selectTab('all');
            } else {
              setState(() {
                selectedGroup = group;
                filter = 'donor';
              });
            }
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(4),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: selected ? red : const Color(0xfffbe4e2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(group, style: TextStyle(
                    color: selected ? Colors.white : const Color(0xff811525),
                    fontSize: 14, fontWeight: FontWeight.bold,
                  )),
                ),
                Text('$count'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget bloodSummary() {
    final totals = {
      for (final row in counts) row['name'] as String: row['total'] as int,
    };
    final donors = totals.values.fold<int>(0, (a, b) => a + b);
    final requests = items.where((x) =>
        x['kind'] == 'need' && x['state'] != 'pending').length;
    return Column(
      children: [
        LayoutBuilder(builder: (context, box) {
          final stacked = box.maxWidth < 280 || MediaQuery.textScalerOf(context).scale(14) > 20;
          final width = stacked ? box.maxWidth : (box.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10, runSpacing: 8,
            children: [
              SizedBox(width: width, child: summary(Icons.groups, green,
                  '$donors', t('Total Donors', 'कुल रक्तदाता'))),
              // Requests are paginated. Never present a partial count as final.
              SizedBox(width: width, child: summary(Icons.water_drop_outlined, red,
                  more ? '$requests+' : '$requests', t('Active Requests', 'सक्रिय अनुरोध'))),
            ],
          );
        }),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('Donors by Blood Group', 'ब्लड ग्रुप के अनुसार रक्तदाता'), style: heading),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, box) {
                final columns = box.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 16 ? 2 : 4;
                return Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    for (final group in groups)
                      SizedBox(
                        width: (box.maxWidth - 8 * (columns - 1)) / columns,
                        child: groupButton(group, totals[group] ?? 0),
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget parcelIcon(double size, Color color) => SizedBox.square(
    dimension: size,
    child: Stack(
      children: [
        Icon(Icons.inventory_2_outlined, color: color, size: size * .82),
        Align(
          alignment: Alignment.bottomRight,
          child: DecoratedBox(
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Icon(Icons.search, color: color, size: size * .56),
          ),
        ),
      ],
    ),
  );

  Widget itemSummary() {
    String count(String kind) {
      final total = items.where((row) => row['kind'] == kind).length;
      return more ? '$total+' : '$total';
    }

    return LayoutBuilder(builder: (context, box) {
      final stack = box.maxWidth < 280 || MediaQuery.textScalerOf(context).scale(14) > 20;
      final width = stack ? box.maxWidth : (box.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          SizedBox(
            width: width,
            child: summary(Icons.search, rust, count('lost'), t('Lost Items', 'खोई वस्तुएँ')),
          ),
          SizedBox(
            width: width,
            child: summary(Icons.inventory, green, count('found'), t('Found Items', 'मिली वस्तुएँ')),
          ),
        ],
      );
    });
  }

  Widget itemRow(RowData x) {
    final lost = x['kind'] == 'lost';
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 76,
            height: 64,
            child: x['photo'] == true
                ? BoardImage(x['id'], widget.admin, thumbnail: true,
                    key: ValueKey(x['id']))
                : ColoredBox(
                    color: paper,
                    child: Icon(Icons.inventory_2_outlined, color: lost ? rust : green),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: lost ? const Color(0xffffe1de) : const Color(0xffe0f3df),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(boardLabel(x['kind']), style: TextStyle(
                      color: lost ? red : green, fontWeight: FontWeight.bold,
                    )),
                  ),
                  Text(whenPosted(x['created']), style: const TextStyle(fontSize: 12)),
                ],
              ),
              PublishedText(x['title'], hindi: hi, style: heading),
              if ((x['place'] ?? '') != '')
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16),
                    const SizedBox(width: 3),
                    Expanded(child: PublishedText(x['place'], hindi: hi)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget boardAction(String kind) {
    final (icon, title, subtitle) = switch (kind) {
      'lost' => (Icons.search, boardLabel(kind),
          t('Tell us what went missing', 'क्या खोया है, हमें बताएं')),
      'found' => (Icons.volunteer_activism, boardLabel(kind),
          t('Help return it to its owner', 'मालिक तक पहुँचाने में मदद करें')),
      'need' => (Icons.bloodtype, t('Request Blood', 'रक्त का अनुरोध करें'),
          t('Raise a blood requirement', 'खून की ज़रूरत बताएं')),
      _ => (Icons.person_add, t('Become a Donor', 'रक्तदाता बनें'),
          t('Register yourself as a blood donor', 'रक्तदाता के रूप में पंजीकरण करें')),
    };
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: (kind == 'lost' || kind == 'need') ? red : green,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: () => add(kind),
      child: Row(
        children: [
          Icon(icon, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: heading),
                Text(subtitle,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }

  Widget boardTabs(List<String> choices) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xfff5f3f1), borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        for (final kind in ['all', ...choices])
          Expanded(
            flex: kind == 'need' ? 3 : 2,
            child: Semantics(
              selected: filter == kind,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  backgroundColor: filter == kind ? green : Colors.transparent,
                  foregroundColor: filter == kind ? Colors.white : navy,
                ),
                onPressed: () => selectTab(kind),
                child: Text(switch (kind) {
                  'need' => t('Blood Requests', 'रक्त अनुरोध'),
                  'donor' => t('Donors', 'रक्तदाता'),
                  _ => boardLabel(kind),
                }, textAlign: TextAlign.center),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visible = items.where((x) =>
        (filter == 'all' || x['kind'] == filter) &&
        (selectedGroup == null || x['title'] == selectedGroup));
    final choices = blood ? ['need', 'donor'] : ['lost', 'found'];
    return RefreshIndicator(
      onRefresh: () => load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              BackButton(onPressed: widget.back),
              Expanded(child: Text(t('Gram Panchayat Dhindha', 'ग्राम पंचायत ढीण्ढा'))),
              ClipRect(
                child: CustomPaint(size: const Size(90, 50), painter: VillagePainter()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xffffe5d7), borderRadius: BorderRadius.circular(16),
                ),
                child: blood ? const Icon(Icons.water_drop, color: red, size: 32) : parcelIcon(32, rust),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(blood ? t('Blood Donors', 'रक्तदाता') : t('Lost & Found', 'खोया पाया'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 24))),
            ],
          ),
          const SizedBox(height: 18),
          if (failedAppend != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                loaded
                    ? t(
                        'Update failed. Showing earlier results.',
                        'नई जानकारी नहीं मिली। पुराने नतीजे दिख रहे हैं।',
                      )
                    : t(
                        'Could not load the board.',
                        'बोर्ड की जानकारी नहीं मिली।',
                      ),
              ),
              trailing: TextButton(
                onPressed: busy ? null : () => load(failedAppend!),
                child: Text(t('Retry', 'फिर कोशिश करें')),
              ),
            ),
          if (loaded) blood ? bloodSummary() : itemSummary(),
          if (!widget.admin) ...[
            const SizedBox(height: 14),
            boardAction(choices.first),
            const SizedBox(height: 10),
            boardAction(choices.last),
          ],
          const SizedBox(height: 16),
          boardTabs(choices),
          if (busy && items.isEmpty) const LinearProgressIndicator(),
          if (!busy && failedAppend == null && visible.isEmpty)
            if (filter != 'all')
              Column(
                children: [
                  Text(
                    more
                        ? t(
                            'No matches on these pages. Load more below.',
                            'इन पन्नों पर मिलान नहीं मिला। नीचे और देखें।',
                          )
                        : t(
                            'No entries match this filter.',
                            'इस फ़िल्टर में कोई जानकारी नहीं है।',
                          ),
                  ),
                  TextButton(
                    onPressed: () => selectTab('all'),
                    child: Text(t('Show all', 'सभी दिखाएँ')),
                  ),
                ],
              )
            else if (blood)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 36),
                decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.bloodtype, size: 52, color: Color(0xffda9696)),
                    Text(t('No entries yet', 'अभी कोई प्रविष्टि नहीं'), style: heading),
                  ],
                ),
              )
            else if (legacy.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 64),
                decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    parcelIcon(80, const Color(0xffdb967e)),
                    const SizedBox(height: 12),
                    Text(t('No items yet', 'अभी कोई वस्तु नहीं है'), style: heading),
                  ],
                ),
              ),
          for (final x in visible)
            Card(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(blood ? 16 : 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!blood)
                      itemRow(x)
                    else ...[
                      PublishedText(
                        x["title"],
                        prefix: '${boardLabel(x["kind"])} · ',
                        hindi: hi,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if ((x['place'] ?? '') != '')
                        PublishedText(x['place'], hindi: hi),
                      Text(
                        [
                          whenPosted(x['created']),
                          if (x['expires'] != null) expiryLabel(x),
                        ].join(' · '),
                      ),
                    ],
                    if (x['detail'] != '')
                      PublishedText(
                        x['detail'],
                        hindi: hi,
                        allowOriginal: true,
                      ),
                    if (x['state'] == 'pending')
                      Text(t('Under review', 'समीक्षाधीन')),
                    if (blood && x['photo'] == true)
                      BoardImage(x['id'], widget.admin, key: ValueKey(x['id'])),
                    if (widget.admin) ...[
                      Text(x['person']),
                      TextButton.icon(
                        icon: const Icon(Icons.phone),
                        label: Text(x['phone']),
                        onPressed: () async {
                          try {
                            await device.invokeMethod('dial', x['phone']);
                          } catch (_) {
                            if (context.mounted)
                              message(
                                context,
                                t('Dialer unavailable', 'डायलर उपलब्ध नहीं'),
                              );
                          }
                        },
                      ),
                    ],
                    if (x['kind'] == 'need') matches(x),
                    Wrap(
                      children: [
                        if (widget.admin && x['state'] == 'pending')
                          TextButton(
                            onPressed: () => change(x, true),
                            child: Text(t('Approve', 'मंज़ूर करें')),
                          ),
                        if (widget.admin || x['mine'] == true)
                          TextButton(
                            onPressed: () => change(x, false),
                            child: Text(t('Remove', 'हटाएँ')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (more && !busy)
            TextButton(
              onPressed: () => load(true),
              child: Text(t('More', 'और देखें')),
            ),
          if (filter == 'all')
            for (final x in legacy)
              ListTile(
                title: PublishedText(x['title'], hindi: hi),
                subtitle: PublishedText(
                  x['detail'],
                  hindi: hi,
                  allowOriginal: true,
                ),
              ),
        ],
      ),
    );
  }
}

class BoardImage extends StatefulWidget {
  final String id;
  final bool admin;
  final bool thumbnail;
  const BoardImage(this.id, this.admin, {this.thumbnail = false, super.key});
  @override
  State<BoardImage> createState() => _BoardImage();
}

class _BoardImage extends State<BoardImage> {
  late final future = api.call(widget.admin ? 'inspectImage' : 'boardImage', {
    'id': widget.id,
  });
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, s) {
      if (widget.thumbnail) {
        if (!s.hasData) {
          return Icon(s.hasError ? Icons.broken_image_outlined : Icons.image_outlined,
              semanticLabel: s.hasError
                  ? t('Photo pending or unavailable', 'फ़ोटो समीक्षा में या अनुपलब्ध')
                  : null);
        }
        final bytes = base64Decode(s.data!['image']);
        return InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(bytes))),
          ),
          child: Image.memory(bytes, fit: BoxFit.cover,
              semanticLabel: t('View photo', 'फ़ोटो देखें')),
        );
      }
      return s.hasData
        ? Image.memory(base64Decode(s.data!['image']), height: 180)
        : Text(
            s.hasError
                ? t(
                    'Photo pending or unavailable',
                    'फ़ोटो समीक्षा में या अनुपलब्ध',
                  )
                : '…',
          );
    },
  );
}

class EntryForm extends StatefulWidget {
  final String kind;
  const EntryForm(this.kind, {super.key});
  @override
  State<EntryForm> createState() => _EntryForm();
}

class _EntryForm extends State<EntryForm> {
  String submissionKey = uuid();
  String? previousSubmission;
  final form = GlobalKey<FormState>();
  final data = <String, dynamic>{};
  final note = TextEditingController();
  bool consent = false, busy = false;
  bool get blood => ['donor', 'need'].contains(widget.kind);
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || !form.currentState!.validate() || !consent) return;
    setState(() => busy = true);
    try {
      final payload = <String, dynamic>{
        'kind': widget.kind,
        ...data,
        'detail': note.text.trim(),
        'consent': true,
      };
      if (widget.kind == 'need') {
        final current = jsonEncode(payload);
        if (previousSubmission != null && previousSubmission != current)
          submissionKey = uuid();
        previousSubmission = current;
        payload.addAll({'publishGroup': true, 'submissionKey': submissionKey});
      }
      await api.call('submitEntry', payload);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        message(context, e);
      }
    }
  }

  Widget field(String name, String title, int size) => TextFormField(
    decoration: InputDecoration(labelText: title),
    maxLength: size,
    keyboardType: name == 'phone' ? TextInputType.phone : null,
    onChanged: (s) => data[name] = s.trim(),
    validator: (v) =>
        v == null ||
            v.trim().isEmpty ||
            name == 'phone' && !RegExp(r'^[0-9]{10}$').hasMatch(v.trim())
        ? t('Check this field', 'जानकारी जाँचें')
        : null,
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(boardLabel(widget.kind))),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              endpoint == pilotUrl
                  ? t(
                      'Use a number where you can be reached. Keep phone numbers out of the public details.',
                      'वह नंबर दें जिस पर आपसे संपर्क हो सके। सार्वजनिक विवरण में फ़ोन नंबर न लिखें।',
                    )
                  : t(
                      'For testing, use fictional contact details.',
                      'परीक्षण के लिए केवल काल्पनिक जानकारी भरें।',
                    ),
            ),
            const SizedBox(height: 12),
            if (blood)
              DropdownButtonFormField<String>(
                decoration: InputDecoration(
                  labelText: t('Blood group', 'ब्लड ग्रुप'),
                ),
                items: [
                  for (final g in groups)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => data['title'] = v,
                validator: (v) =>
                    v == null ? t('Choose a group', 'समूह चुनें') : null,
              )
            else
              field('title', t('Item', 'क्या चीज़'), 100),
            const SizedBox(height: 10),
            field(
              'place',
              widget.kind == 'need'
                  ? t('Where and when', 'कहाँ और कब')
                  : t('Area', 'जगह'),
              120,
            ),
            TextField(
              controller: note,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: t('Details', 'विवरण'),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.mic),
                  tooltip: t('Dictate', 'बोलें'),
                  onPressed: () async {
                    try {
                      final text = await device.invokeMethod<String>(
                        'voice',
                        hi ? 'hi-IN' : 'en-IN',
                      );
                      if (mounted && text != null)
                        note.text = '${note.text} $text'.trim();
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
            if (!blood) ...[
              if (data['photo'] != null)
                Image.memory(base64Decode(data['photo']), height: 120),
              Wrap(
                children: [
                  for (final source in ['camera', 'photo'])
                    TextButton(
                      onPressed: () async {
                        try {
                          final photo = await pick(source);
                          if (mounted && photo != null)
                            setState(() => data['photo'] = photo);
                        } catch (_) {
                          if (context.mounted)
                            message(
                              context,
                              t('Photo unavailable', 'फ़ोटो उपलब्ध नहीं'),
                            );
                        }
                      },
                      child: Text(
                        source == 'camera'
                            ? t('Camera', 'कैमरा')
                            : t('Gallery', 'गैलरी'),
                      ),
                    ),
                  if (data['photo'] != null)
                    TextButton(
                      onPressed: () => setState(() => data.remove('photo')),
                      child: Text(t('Remove', 'हटाएँ')),
                    ),
                ],
              ),
            ],
            field('person', t('Name · private', 'नाम · निजी'), 80),
            field('phone', t('Mobile · private', 'मोबाइल · निजी'), 10),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: consent,
              onChanged: (v) => setState(() => consent = v == true),
              title: Text(
                widget.kind == 'need'
                    ? t(
                        'Publish my blood group request and posting time immediately in the feed and alerts for 24 hours. Only the admin can see my contact and other details.',
                        'खून का ग्रुप और समय 24 घंटे के लिए तुरंत फ़ीड और सूचनाओं में दिखाएँ। मेरा संपर्क और बाकी विवरण केवल व्यवस्थापक देख सकेंगे।',
                      )
                    : blood
                    ? t(
                        'An admin may contact me. Ask me before sharing my number.',
                        'व्यवस्थापक मुझे फ़ोन कर सकते हैं। मेरा नंबर साझा करने से पहले अनुमति लें।',
                      )
                    : t(
                        'Publish item, area, details and photo after review. Only admins may contact me.',
                        'समीक्षा के बाद चीज़, जगह, विवरण और फ़ोटो प्रकाशित करें। केवल व्यवस्थापक मुझसे संपर्क करें।',
                      ),
              ),
            ),
            FilledButton(
              onPressed: busy || !consent ? null : send,
              child: Text(
                widget.kind == 'need'
                    ? t('Publish now', 'अभी प्रकाशित करें')
                    : t('Submit', 'भेजें'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
