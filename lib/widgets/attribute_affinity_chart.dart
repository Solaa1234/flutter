import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 원작 스타일 삼각 순환 속성 상성 다이어그램 (🔥불 → 🌪바람 → 💧물 → 🔥불)
class AttributeAffinityChart extends StatelessWidget {
  /// 다이어그램 정사각 크기 (기본 68px)
  final double size;

  const AttributeAffinityChart({
    super.key,
    this.size = 68,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '속성 상성: 🔥불 > 🌪바람 > 💧물 > 🔥불 (약점 2.0x / 반감 0.5x)',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.68),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.amberAccent.withValues(alpha: 0.55),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 6,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size * 0.88,
              child: CustomPaint(
                painter: _AffinityTrianglePainter(),
              ),
            ),
            const Text(
              '약점 2.0x',
              style: TextStyle(
                color: Colors.amberAccent,
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AffinityTrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 2;
    final radius = math.min(size.width, size.height) * 0.34;

    // 3개 속성 구슬 중심 좌표 (상단: 불, 우하단: 바람, 좌하단: 물)
    final firePos = Offset(cx, cy - radius);
    final windPos = Offset(
      cx + radius * math.cos(math.pi / 6),
      cy + radius * math.sin(math.pi / 6),
    );
    final waterPos = Offset(
      cx - radius * math.cos(math.pi / 6),
      cy + radius * math.sin(math.pi / 6),
    );

    // 순환 화살표 그리기 (불 -> 바람 -> 물 -> 불)
    _drawCurvedArrow(
      canvas,
      firePos,
      windPos,
      const Color(0xFFFF7043),
      Offset(cx, cy),
    );
    _drawCurvedArrow(
      canvas,
      windPos,
      waterPos,
      const Color(0xFF66BB6A),
      Offset(cx, cy),
    );
    _drawCurvedArrow(
      canvas,
      waterPos,
      firePos,
      const Color(0xFF42A5F5),
      Offset(cx, cy),
    );

    // 3개 속성 3D 광택 구슬 + 라벨
    _drawOrb(
      canvas,
      firePos,
      const Color(0xFFFF5252),
      const Color(0xFFB71C1C),
      '불',
    );
    _drawOrb(
      canvas,
      windPos,
      const Color(0xFF66BB6A),
      const Color(0xFF1B5E20),
      '풍',
    );
    _drawOrb(
      canvas,
      waterPos,
      const Color(0xFF42A5F5),
      const Color(0xFF0D47A1),
      '수',
    );
  }

  void _drawCurvedArrow(
    Canvas canvas,
    Offset from,
    Offset to,
    Color color,
    Offset center,
  ) {
    const orbRadius = 11.5;
    final dir = (to - from);
    final dist = dir.distance;
    if (dist <= orbRadius * 2) return;

    final unit = dir / dist;
    final start = from + unit * (orbRadius + 1.5);
    final end = to - unit * (orbRadius + 3.0);

    // 바깥쪽으로 살짝 휘는 제어점
    final mid = (start + end) / 2;
    final outDir = mid - center;
    final outUnit = outDir.distance > 0 ? outDir / outDir.distance : Offset.zero;
    final control = mid + outUnit * 6.5;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    canvas.drawPath(path, paint);

    // 화살촉 그리기
    final tangent = end - control;
    final angle = math.atan2(tangent.dy, tangent.dx);
    const arrowLen = 5.5;
    const arrowAngle = 0.55;
    final headPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final headPath = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - arrowLen * math.cos(angle - arrowAngle),
        end.dy - arrowLen * math.sin(angle - arrowAngle),
      )
      ..lineTo(
        end.dx - arrowLen * math.cos(angle + arrowAngle),
        end.dy - arrowLen * math.sin(angle + arrowAngle),
      )
      ..close();
    canvas.drawPath(headPath, headPaint);
  }

  void _drawOrb(
    Canvas canvas,
    Offset center,
    Color lightColor,
    Color darkColor,
    String label,
  ) {
    const r = 10.5;
    final rect = Rect.fromCircle(center: center, radius: r);
    final orbPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.35),
        colors: [Colors.white, lightColor, darkColor],
        stops: const [0.0, 0.42, 1.0],
      ).createShader(rect);

    canvas.drawCircle(center, r, orbPaint);

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, r, borderPaint);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          shadows: [Shadow(blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
