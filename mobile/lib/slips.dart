part of 'main.dart';

int? slipNumber(String input) {
  var s = input.trim();
  for (var n = 0; n < 10; n++) {
    s = s.replaceAll('०१२३४५६७८९'[n], n.toString());
  }
  return int.tryParse(s, radix: 10);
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

class AddVoterSlip extends StatefulWidget {
  const AddVoterSlip({super.key});
  @override
  State<AddVoterSlip> createState() => _AddVoterSlipState();
}

class _AddVoterSlipState extends State<AddVoterSlip> {
  String name = '', house = '', serial = '';
  int? ward;
  bool busy = false;
  String? error;
  Future<void> save() async {
    final n = slipNumber(serial);
    final h = slipNumber(house);
    if (ward == null ||
        name.trim().length < 2 ||
        n == null ||
        n <= 0 ||
        (house.isNotEmpty && h == null)) {
      setState(
        () => error = t(
          'Check the name, ward and serial.',
          'नाम, वार्ड और क्रमांक जाँचें।',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.call('addSlip', {
        'name': name.trim(),
        'serial': n,
        'ward': ward,
        if (h != null) 'house': h,
      });
      if (!mounted) return;
      message(context, t('Slip added', 'पर्ची जोड़ी गई'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = e.toString().contains('already exist')
              ? t(
                  'This ward and serial already exist.',
                  'यह वार्ड और क्रमांक पहले से दर्ज हैं।',
                )
              : t(
                  'Could not add slip. Check details and admin access.',
                  'पर्ची नहीं जुड़ी। विवरण और एडमिन लॉगिन जाँचें।',
                );
        });
    }
  }

  Widget number(String label, ValueChanged<String> onChanged) => TextField(
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp('[0-9०-९]')),
      LengthLimitingTextInputFormatter(6),
    ],
    onChanged: onChanged,
  );
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(t('Add slip', 'पर्ची जोड़ें')),
    content: AbsorbPointer(
      absorbing: busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t(
              'Check the roll first. Name, ward and serial will be public.',
              'पहले सूची जाँचें। नाम, वार्ड और क्रमांक सार्वजनिक होंगे।',
            ),
          ),
          TextField(
            decoration: InputDecoration(labelText: t('Name', 'नाम')),
            maxLength: 80,
            onChanged: (v) => name = v,
          ),
          DropdownButtonFormField<int>(
            decoration: InputDecoration(labelText: t('Ward', 'वार्ड')),
            items: [
              for (final w in wardDirectory)
                DropdownMenuItem<int>(
                  value: w['id'],
                  child: Text(w['id'].toString()),
                ),
            ],
            onChanged: (v) => ward = v,
          ),
          number(t('Roll serial', 'मतदाता क्रमांक'), (v) => serial = v),
          number(
            t('House number (optional)', 'मकान संख्या (वैकल्पिक)'),
            (v) => house = v,
          ),
          if (error != null) Text(error!, style: const TextStyle(color: rust)),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: Text(t('Cancel', 'रद्द करें')),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(t('Publish slip', 'पर्ची प्रकाशित करें')),
      ),
    ],
  );
}
