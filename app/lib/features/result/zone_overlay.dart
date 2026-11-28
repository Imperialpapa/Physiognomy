import 'package:flutter/material.dart';

import '../analysis/engine.dart';
import '../analysis/zones.dart';

/// 정렬 크롭 위에 부위 사각형과 이름을 그린다. 화소가 부족한 부위는 빨간색.
class ZoneOverlayPainter extends CustomPainter {
  const ZoneOverlayPainter({required this.zones, required this.counts});

  final Map<String, List<double>> zones;
  final Map<String, int> counts;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / kCropSize;
    for (final z in zoneDefs) {
      final r = zones[z.id];
      if (r == null || r.length != 4) continue;
      final ok = (counts[z.id] ?? 0) >= kMinZonePixels;
      final color = ok ? Color(0xFF000000 | z.color) : Colors.redAccent;
      final rect = Rect.fromLTRB(r[0] * k, r[1] * k, r[2] * k, r[3] * k);
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: z.label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            shadows: const [Shadow(blurRadius: 3, color: Colors.black)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.left + 1, rect.top - tp.height));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(ZoneOverlayPainter old) =>
      old.zones != zones || old.counts != counts;
}
