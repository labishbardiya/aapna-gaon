part of 'main.dart';

String village(String name) => hi
    ? const {
            'Dhindha': 'ढींढा',
            'Bhagwatpura': 'भगवतपुरा',
            'Chandsinghpura': 'चाँदसिंहपुरा',
            'Kanderiyan Ki Dhani': 'कांदेरियों की ढाणी',
          }[name] ??
          name
    : name;

String whenPosted(String time) {
  final d = DateTime.now().difference(DateTime.parse(time));
  if (d.inDays > 0) return t('${d.inDays}d ago', '${d.inDays} दिन पहले');
  if (d.inHours > 0) return t('${d.inHours}h ago', '${d.inHours} घंटे पहले');
  return t('Recently', 'अभी');
}

class PublicPhoto extends StatefulWidget {
  final String ticket, type;
  final bool thumbnail;
  const PublicPhoto(
    this.ticket, {
    this.type = 'before',
    this.thumbnail = false,
    super.key,
  });
  @override
  State<PublicPhoto> createState() => _PublicPhoto();
}

class _PublicPhoto extends State<PublicPhoto> {
  late final data = api.call(widget.type, {
    'ticket': widget.ticket,
    'thumbnail': widget.thumbnail,
  });
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (_, snap) {
      if (snap.hasError)
        return Text(t('Photo unavailable', 'फ़ोटो उपलब्ध नहीं'));
      if (!snap.hasData) return const LinearProgressIndicator();
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          base64Decode(snap.data!['image']),
          width: double.infinity,
          height: widget.thumbnail ? 162 : null,
          fit: widget.thumbnail ? BoxFit.cover : BoxFit.contain,
          semanticLabel: widget.type == 'before'
              ? t('Reported problem', 'समस्या की फ़ोटो')
              : t('Repair', 'काम की फ़ोटो'),
        ),
      );
    },
  );
}

String eventName(String value) => switch (value) {
  'REPORT_CREATED' => t('Report received', 'शिकायत दर्ज हुई'),
  'APPROVE' => t('Published by Panchayat', 'पंचायत ने प्रकाशित किया'),
  'START' => t('Work started', 'काम शुरू हुआ'),
  'REFER' => t('Referred to department', 'विभाग को भेजा'),
  'UPDATE' => t('Progress update', 'काम की जानकारी'),
  'RESOLVE' => t('Resolved', 'समस्या हल हुई'),
  'CONFIRM' => t('Confirmed by reporter', 'शिकायतकर्ता ने पुष्टि की'),
  'REOPEN' => t('Reopened', 'फिर से खोला'),
  'REJECT' => t('Declined', 'अस्वीकार'),
  'MERGE' => t('Merged', 'जोड़ा गया'),
  _ => value,
};

extension RegisterWidgets on _Home {
  void register({String? stage, int? ward, bool mine = false}) {
    filter = stage;
    area = ward;
    onlyMine = mine;
    navigate(3);
  }

  Widget overview() {
    final notice = stats['notice'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Column(
        children: [
          if (notice != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.campaign_outlined, color: rust),
              title: Text(notice['title']),
              subtitle: Text(
                notice['detail'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => service('notice'),
            ),
          if (stats.isNotEmpty)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  for (final metric in [
                    ('total', t('Reports', 'कुल'), null),
                    ('active', t('Ongoing', 'काम जारी'), 'IN_PROGRESS'),
                    ('done', t('Resolved', 'हल हुईं'), 'RESOLVED'),
                    ('late', t('Overdue', 'देरी'), 'late'),
                  ])
                    Expanded(
                      child: InkWell(
                        onTap: () => register(stage: metric.$3),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            children: [
                              Text(
                                '${stats[metric.$1]}',
                                style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  color: metric.$1 == 'late' ? rust : navy,
                                ),
                              ),
                              Text(
                                metric.$2,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (stats['days'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${t("Average resolution", "औसत समाधान")} · ${stats["days"]} ${t("days", "दिन")}',
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final link in [
                ('voter', Icons.how_to_vote_outlined, t('Voter slip', 'पर्ची')),
                ('blood', Icons.bloodtype_outlined, t('Donors', 'रक्तदाता')),
                ('contact', Icons.call_outlined, t('Numbers', 'नंबर')),
                ('notice', Icons.campaign_outlined, t('Notices', 'सूचना')),
                (
                  'scheme',
                  Icons.account_balance_outlined,
                  t('Schemes', 'योजनाएँ'),
                ),
              ])
                Expanded(
                  child: InkWell(
                    onTap: () => service(link.$1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        children: [
                          Icon(link.$2, color: rust),
                          const SizedBox(height: 4),
                          Text(
                            link.$3,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget filters() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButton<int>(
                value: area ?? 0,
                isExpanded: true,
                items: [
                  DropdownMenuItem(
                    value: 0,
                    child: Text(t('All villages', 'सभी गाँव')),
                  ),
                  for (final w in wards)
                    DropdownMenuItem<int>(
                      value: w['id'],
                      child: Text(village(w['name'])),
                    ),
                ],
                onChanged: (v) => register(
                  ward: v == 0 ? null : v,
                  stage: filter,
                  mine: onlyMine,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: Text(t('Mine', 'मेरी रिपोर्ट')),
              selected: onlyMine,
              onSelected: (v) => register(mine: v, ward: area, stage: filter),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final option in [
                (null, t('All', 'सभी')),
                ('SUBMITTED', t('Open', 'दर्ज')),
                ('IN_PROGRESS', t('In progress', 'काम जारी')),
                ('RESOLVED', t('Resolved', 'हल हुईं')),
                ('late', t('Overdue', 'देरी')),
                ('referred', t('Referred', 'विभाग को भेजा')),
                ('shared', t('Multiple people', 'अधिक लोग')),
                ('photos', t('Before & after', 'पहले और बाद')),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(option.$2),
                    selected: filter == option.$1,
                    onSelected: (_) =>
                        register(stage: option.$1, ward: area, mine: onlyMine),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ),
  );
}
