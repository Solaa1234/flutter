import 'package:flutter/material.dart';

/// 원작 난이도 선택 / 덱 선택 화면 공통 어두운 석조 성당 홀 배경
class CathedralHallBackdrop extends StatelessWidget {
  const CathedralHallBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CathedralHallPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _CathedralHallPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. 어두운 석조 아치 배경 그라데이션
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF1F1D19),
            Color(0xFF2D2820),
            Color(0xFF1A1714),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 2. 원근 석조 기둥과 고딕 아치 실루엣
    final pillarPaint = Paint()..color = const Color(0xFF171512).withValues(alpha: 0.75);
    final archPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = const Color(0xFF3E3629).withValues(alpha: 0.55);

    for (final xFactor in [0.16, 0.38, 0.62, 0.84]) {
      final px = w * xFactor;
      canvas.drawRect(
        Rect.fromLTWH(px - w * 0.025, h * 0.08, w * 0.05, h * 0.92),
        pillarPaint,
      );
      canvas.drawArc(
        Rect.fromCenter(center: Offset(px, h * 0.28), width: w * 0.22, height: h * 0.38),
        3.14159,
        3.14159,
        false,
        archPaint,
      );
    }

    // 3. 중앙 부드러운 황금빛 광원
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.42),
      w * 0.35,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD54F).withValues(alpha: 0.09),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(w * 0.50, h * 0.42), radius: w * 0.35),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
