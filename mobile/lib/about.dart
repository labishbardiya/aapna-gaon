part of 'main.dart';

class _About extends StatelessWidget {
  const _About(this.back);
  final VoidCallback back;

  @override
  Widget build(BuildContext context) {
    final sections = [
      (
        Icons.account_balance_outlined,
        t('A community app', 'यह गाँव का ऐप है'),
        t(
          'Aapna Gaon is run independently. Reports here do not go to the government. For an official complaint, call Rajasthan Sampark on 181.',
          'अपना गाँव सरकारी पोर्टल नहीं है। यहाँ दर्ज शिकायत सरकार को नहीं भेजी जाती। सरकारी शिकायत के लिए राजस्थान संपर्क पर 181 मिलाएँ।',
        ),
      ),
      (
        Icons.people_outline,
        t('Facing the same problem?', 'आपको भी यही परेशानी है?'),
        t(
          'Check the Register first. If someone has already reported the problem, tap “Same issue”. Follow it under My issues.',
          'पहले रजिस्टर देखें। शिकायत पहले से दर्ज है तो “मेरी भी यही समस्या है” दबाएँ। आगे की जानकारी “मेरी रिपोर्ट” में देखें।',
        ),
      ),
      (
        Icons.lock_outline,
        t(
          'Your callback number stays private',
          'शिकायत का फ़ोन नंबर निजी रहता है',
        ),
        t(
          'Only admins see the callback number you enter on a report. Keep phone numbers out of public descriptions and photos.',
          'शिकायत में संपर्क के लिए दिया गया नंबर सिर्फ़ प्रशासक देख सकते हैं। समस्या के विवरण या फ़ोटो में फ़ोन नंबर न डालें।',
        ),
      ),
      (
        Icons.photo_camera_outlined,
        t('A photo shows the repair', 'काम पूरा होने की तस्वीर'),
        t(
          'Before marking a complaint resolved, the admin must share a photo of the completed work. Open the complaint to see it.',
          'शिकायत को “हल हुआ” बताने से पहले प्रशासक को पूरे हुए काम की तस्वीर साझा करनी होती है। तस्वीर देखने के लिए शिकायत खोलें।',
        ),
      ),
      (
        Icons.schedule_outlined,
        t('See what’s delayed', 'कहाँ देरी हुई?'),
        t(
          'Open a complaint to see dated updates. If a deadline is set and passes while the issue is open, the Register shows “Overdue”.',
          'शिकायत खोलकर तारीख़ के साथ हर अपडेट देखें। तय तारीख़ तक समस्या हल न हो तो रजिस्टर में “देरी” दिखती है।',
        ),
      ),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Row(
          children: [
            BackButton(onPressed: back),
            Expanded(
              child: Text(
                t('About Aapna Gaon', 'अपना गाँव के बारे में'),
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(20),
          margin: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: peach,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.holiday_village_rounded, color: rust, size: 32),
              const SizedBox(height: 10),
              Text(
                t('Dhindha Gram Panchayat', 'ग्राम पंचायत ढींढा'),
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  color: navy,
                ),
              ),
              Text(
                t('Jobner, Jaipur · 9 wards', 'जोबनेर, जयपुर · 9 वार्ड'),
                style: const TextStyle(
                  color: rust,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'Report a leaking tap or a broken streetlight, find local help and see what has been fixed. No resident login needed.',
                  'नल टपक रहा है या गली की बत्ती बंद है? बिना लॉगिन किए समस्या लिखें, मदद ढूँढें और देखें कि क्या काम हुआ।',
                ),
                style: const TextStyle(fontSize: 16, height: 1.5, color: navy),
              ),
            ],
          ),
        ),
        for (final (icon, heading, body) in sections)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: canvas,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: rust, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          heading,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: navy,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    color: muted,
                  ),
                ),
                if (icon == Icons.account_balance_outlined)
                  TextButton.icon(
                    icon: const Icon(Icons.phone_outlined),
                    label: Text(
                      t('Rajasthan Sampark · 181', 'राजस्थान संपर्क · 181'),
                    ),
                    onPressed: () async {
                      try {
                        await device.invokeMethod('dial', '181');
                      } catch (_) {
                        if (context.mounted)
                          message(
                            context,
                            t('Dial 181 manually', 'फ़ोन से 181 मिलाएँ'),
                          );
                      }
                    },
                  ),
              ],
            ),
          ),
        if (Platform.isAndroid) const NotificationTestVersion(),
      ],
    );
  }
}

class NotificationTestVersion extends StatefulWidget {
  const NotificationTestVersion({super.key});
  @override
  State<NotificationTestVersion> createState() =>
      _NotificationTestVersionState();
}

class _NotificationTestVersionState extends State<NotificationTestVersion> {
  final version = device.invokeMethod<String>('appVersion');
  int taps = 0;

  Future<void> tap() async {
    if (++taps < 7) return;
    taps = 0;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Test notifications?', 'सूचनाएँ जाँचें?')),
        content: Text(
          t(
            'Allow a private test on this phone for up to five minutes. This sends no village alert.',
            'इस फ़ोन पर पाँच मिनट तक निजी जाँच की अनुमति दें। गाँव में कोई सूचना नहीं जाएगी।',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Cancel', 'रद्द करें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Start test', 'जाँच शुरू करें')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final topic = device.invokeMethod<String>('startPushTest');
    Timer? timeout;
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) {
          timeout ??= Timer(const Duration(minutes: 5), () {
            if (ctx.mounted && ModalRoute.of(ctx)?.isCurrent == true)
              Navigator.pop(ctx);
          });
          return AlertDialog(
            title: Text(t('Notification test', 'सूचना की जाँच')),
            content: SingleChildScrollView(
              child: FutureBuilder<String?>(
                future: topic,
                builder: (_, snap) {
                  if (snap.connectionState != ConnectionState.done)
                    return const LinearProgressIndicator();
                  return Text(
                    snap.data ??
                        t(
                          'Check internet and notification permissions, then try again.',
                          'इंटरनेट और सूचना की अनुमति जाँचकर दोबारा प्रयास करें।',
                        ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(t('Finish', 'समाप्त करें')),
              ),
            ],
          );
        },
      );
    } finally {
      timeout?.cancel();
      await device.invokeMethod<void>('finishPushTest');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: version,
    builder: (_, snap) => snap.hasData
        ? TextButton(onPressed: tap, child: Text('Aapna Gaon v${snap.data}'))
        : const SizedBox.shrink(),
  );
}
