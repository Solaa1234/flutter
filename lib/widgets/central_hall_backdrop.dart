import 'package:flutter/material.dart';

/// 원작 중앙광장(센트럴 홀) 로비 배경을 그리는 CustomPainter
class CentralHallBackdrop extends StatelessWidget {
  const CentralHallBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CentralHallPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _CentralHallPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. 맑은 낮 하늘 그라데이션
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * 0.65),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF2E6EC7),
            Color(0xFF69A8E8),
            Color(0xFFCDE9FB),
            Color(0xFFF2F9FF),
          ],
          stops: [0.0, 0.35, 0.72, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, w, h * 0.65)),
    );

    // 2. 부드러운 뭉게구름
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.72);
    for (final c in [
      Offset(w * 0.18, h * 0.28),
      Offset(w * 0.25, h * 0.25),
      Offset(w * 0.76, h * 0.22),
      Offset(w * 0.84, h * 0.26),
    ]) {
      canvas.drawCircle(c, w * 0.06, cloudPaint);
    }

    // 3. 원경 아발론 성채 & 중앙 아치형 고리
    final spirePaint = Paint()..color = const Color(0xFF8DB4DB).withValues(alpha: 0.65);
    final towerData = [
      Rect.fromLTWH(w * 0.36, h * 0.24, w * 0.04, h * 0.32),
      Rect.fromLTWH(w * 0.43, h * 0.18, w * 0.05, h * 0.38),
      Rect.fromLTWH(w * 0.56, h * 0.20, w * 0.045, h * 0.36),
      Rect.fromLTWH(w * 0.64, h * 0.27, w * 0.035, h * 0.29),
      Rect.fromLTWH(w * 0.73, h * 0.29, w * 0.05, h * 0.27),
      Rect.fromLTWH(w * 0.14, h * 0.32, w * 0.06, h * 0.24),
    ];
    for (final rect in towerData) {
      canvas.drawRect(rect, spirePaint);
    }

    // 중앙 링 아치
    canvas.drawCircle(
      Offset(w * 0.52, h * 0.27),
      h * 0.13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0xFFE3F2FD).withValues(alpha: 0.75),
    );

    // 4. 푸른 수로 / 도시 다리 실루엣
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.47, w, h * 0.18),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF5D9BD5),
            Color(0xFF2B6CB0),
          ],
        ).createShader(Rect.fromLTWH(0, h * 0.47, w, h * 0.18)),
    );

    // 중앙 수로 광채
    final bridgePath = Path()
      ..moveTo(w * 0.48, h * 0.47)
      ..lineTo(w * 0.56, h * 0.47)
      ..lineTo(w * 0.68, h * 0.66)
      ..lineTo(w * 0.36, h * 0.66)
      ..close();
    canvas.drawPath(
      bridgePath,
      Paint()..color = const Color(0xFF90CAF9).withValues(alpha: 0.55),
    );

    // 5. 좌우 테라스 녹지 (나뭇잎 실루엣)
    final foliageDark = Paint()..color = const Color(0xFF245E2B);
    final foliageLight = Paint()..color = const Color(0xFF4C8C3A);
    for (final pos in [
      Offset(w * 0.04, h * 0.66),
      Offset(w * 0.12, h * 0.70),
      Offset(w * 0.22, h * 0.72),
      Offset(w * 0.78, h * 0.71),
      Offset(w * 0.88, h * 0.68),
      Offset(w * 0.96, h * 0.65),
    ]) {
      canvas.drawCircle(pos, h * 0.12, foliageDark);
      canvas.drawCircle(pos.translate(0, -h * 0.02), h * 0.09, foliageLight);
    }

    // 6. 광장 석재 난간 및 테라스 바닥
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.70, w, h * 0.045),
      Paint()..color = const Color(0xFFD7C8A8),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.70, w, 3),
      Paint()..color = const Color(0xFFFFF8E1),
    );

    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.745, w, h * 0.255),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFBFA980),
            Color(0xFF8C7A58),
            Color(0xFF3E3529),
          ],
          stops: [0.0, 0.55, 1.0],
        ).createShader(Rect.fromLTWH(0, h * 0.745, w, h * 0.255)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
