import 'package:flutter/material.dart';

import '../core/theme.dart';

/// رمز أفنار: بيتان كحليان (فاتحان في الوضع الليلي) وسقف ونوافذ وقوس برتقالية.
class AfnaarMark extends StatelessWidget {
  const AfnaarMark({super.key, this.width = 44, this.houses, this.accent});
  final double width;
  final Color? houses;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'أفنار',
      child: SizedBox(
        width: width,
        height: width * 80 / 120,
        child: CustomPaint(painter: _MarkPainter(houses ?? p.logoHouses, accent ?? p.accent)),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.houses, this.accent);
  final Color houses, accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 80);
    final a = Paint()..color = accent;
    final h = Paint()..color = houses;

    Path poly(List<List<double>> pts) {
      final p = Path()..moveTo(pts.first[0], pts.first[1]);
      for (final pt in pts.skip(1)) {
        p.lineTo(pt[0], pt[1]);
      }
      return p..close();
    }

    canvas.drawPath(poly([[38, 22], [60, 8], [82, 22], [76, 26], [60, 16], [44, 26]]), a);
    canvas.drawPath(
        poly([[12, 66], [12, 36], [40, 19], [64, 34], [64, 60], [56, 60], [56, 38], [40, 28], [20, 40], [20, 63]]),
        h);
    canvas.drawPath(poly([[58, 36], [84, 20], [110, 36], [110, 66], [102, 63], [102, 40], [84, 29], [64, 41]]), h);
    for (final x in [28.0, 36.0, 80.0, 88.0]) {
      for (final y in [42.0, 50.0]) {
        canvas.drawRect(Rect.fromLTWH(x, y, 6, 6), a);
      }
    }
    final arc = Path()
      ..moveTo(4, 74)
      ..quadraticBezierTo(60, 56, 116, 74)
      ..quadraticBezierTo(60, 64, 4, 74)
      ..close();
    canvas.drawPath(arc, a);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.houses != houses || old.accent != accent;
}
