part of 'main.dart';

IconData iconFor(String category) => switch (category) {
  'water' => Icons.water_drop_outlined,
  'roads' => Icons.add_road,
  'waste' => Icons.delete_outline,
  'streetlights' => Icons.lightbulb_outline,
  'drainage' => Icons.waves,
  'waterlogging' => Icons.flood_outlined,
  'stray-animals' => Icons.pets_outlined,
  'mosquito-control' => Icons.pest_control_outlined,
  'employment' => Icons.work_outline,
  'housing-pensions' => Icons.house_outlined,
  'education' => Icons.school_outlined,
  'sanitation' => Icons.cleaning_services_outlined,
  _ => Icons.location_on_outlined,
};

const mist = Color(0xffedf3fa),
    pine = Color(0xff22644c),
    leaf = Color(0xffe3f1e9),
    sky = Color(0xff27598a),
    peach = Color(0xffffede2),
    sand = Color(0xfffff0d0),
    wine = Color(0xffa92d40),
    rose = Color(0xffffe7eb),
    line = Color(0xffe5e1da),
    canvas = Color(0xffffffff);

class ServiceIcon extends StatelessWidget {
  final String kind;
  final IconData icon;
  const ServiceIcon(this.kind, this.icon, {super.key});
  @override
  Widget build(BuildContext context) {
    final (ink, fill) = switch (kind) {
      'blood' => (wine, rose),
      'contact' || 'area' || 'event' => (pine, leaf),
      'scheme' || 'office' => (sky, mist),
      'voter' || 'lost' => (navy, sand),
      _ => (rust, peach),
    };
    return CircleAvatar(
      backgroundColor: fill,
      radius: 22,
      child: Icon(icon, color: ink, size: 23),
    );
  }
}

class BannerArt extends StatelessWidget {
  final bool admin;
  final VoidCallback onTap;
  const BannerArt({super.key, required this.admin, required this.onTap});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 6, 16, 0),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(
        colors: [Color(0xffffeed7), Color(0xffffdfb0)],
      ),
    ),
    child: CustomPaint(
      painter: VillagePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 17, 14, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FractionallySizedBox(
              widthFactor: admin ? .68 : .76,
              child: Text(
                admin
                    ? t('Panchayat desk', 'पंचायत डेस्क')
                    : t('Gram Panchayat Dhindha', 'ग्राम पंचायत ढीण्ढा'),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: admin ? 23 : 18,
                  color: navy,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FractionallySizedBox(
              widthFactor: .68,
              alignment: Alignment.centerLeft,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(48, 46),
                  ),
                  onPressed: onTap,
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(
                    admin
                        ? t('Assist a citizen', 'रिपोर्ट में सहायता')
                        : t('Report a problem', 'शिकायत दर्ज करें'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class VillagePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint();
    void rect(double x, double y, double w, double h, int color) =>
        c.drawRect(Rect.fromLTWH(x, y, w, h), p..color = Color(color));
    void dot(double x, double y, double radius, int color) =>
        c.drawCircle(Offset(x, y), radius, p..color = Color(color));
    void shape(List<Offset> v, int color) =>
        c.drawPath(Path()..addPolygon(v, true), p..color = Color(color));
    c.translate(s.width, s.height);
    final k = (s.width / 400).clamp(.65, (s.height / 162).clamp(.65, 1.1));
    c.scale(k, k);
    dot(-56, -119, 29, 0xffffb457);
    dot(-86, -87, 12, 0xfffdf1d7);
    rect(-113, -88, 51, 10, 0xfffdf1d7);
    for (int j = 0; j < 3; j++) {
      final x = -99.0 + j * 28, y = -146.0 - (j % 2) * 9;
      c.drawPath(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + 4, y - 1, x + 7, y + 4)
          ..quadraticBezierTo(x + 9, y, x + 14, y),
        p
          ..color = navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      p.style = PaintingStyle.fill;
    }
    for (final (x, y) in [(-161.0, -66.0), (-50.0, -86.0)]) {
      c.drawOval(
        Rect.fromLTWH(x, y, 180, 120),
        p..color = const Color(0xffedbb75),
      );
    }
    shape([
      Offset(-240, 0),
      Offset(-87, -55),
      Offset(0, -77),
      Offset(0, 0),
    ], 0xffcc9c52);
    void house(double x, double y, double w) {
      rect(x, y, w, 43, 0xfffef0cf);
      rect(x + w * .65, y, w * .35, 43, 0xffe3a96e);
      shape([
        Offset(x - 4, y),
        Offset(x + w * .32, y - 18),
        Offset(x + w * .72, y - 18),
        Offset(x + w + 5, y),
      ], 0xffb94c28);
      rect(x + 7, y + 14, 10, 27, 0xff754536);
      rect(x + w * .7, y + 10, 8, 10, 0xff754536);
    }

    house(-114, -59, 54);
    house(-62, -46, 61);
    for (final x in [-24.0, -129.0]) {
      rect(x - 2, -78, 5, 60, 0xff624432);
      dot(x, -79, 15, 0xff436458);
      dot(x - 10, -67, 12, 0xff577865);
      dot(x + 7, -68, 11, 0xff35564c);
    }
    shape([
      Offset(-420, 0),
      Offset(-160, -19),
      Offset(0, -33),
      Offset(0, 0),
    ], 0xff68806a);
    shape([Offset(-170, 0), Offset(0, -26), Offset(0, 0)], 0xff34544e);
  }

  @override
  bool shouldRepaint(VillagePainter old) => false;
}
