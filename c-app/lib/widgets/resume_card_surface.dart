import 'package:flutter/material.dart';

class ResumeCardSurface extends StatelessWidget {
  const ResumeCardSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x18719AD6),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color(0xFFF5F9FF)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white, width: 1),
        ),
        child: Material(
          color: Colors.transparent,
          child: CustomPaint(painter: const _ResumeCardWaves(), child: child),
        ),
      ),
    ),
  );
}

class _ResumeCardWaves extends CustomPainter {
  const _ResumeCardWaves();

  @override
  void paint(Canvas canvas, Size size) {
    final height = (size.height * 0.22).clamp(20.0, 34.0);
    final backWave = Path()
      ..moveTo(0, size.height)
      ..cubicTo(
        size.width * 0.13,
        size.height - height * 1.5,
        size.width * 0.19,
        size.height - height,
        size.width * 0.38,
        size.height,
      )
      ..close();
    canvas.drawPath(backWave, Paint()..color = const Color(0x207CAFFF));
    final frontWave = Path()
      ..moveTo(0, size.height - height)
      ..cubicTo(
        size.width * 0.08,
        size.height - height * 1.4,
        size.width * 0.13,
        size.height - height * 0.25,
        size.width * 0.25,
        size.height,
      )
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(frontWave, Paint()..color = const Color(0x287FAFFF));
  }

  @override
  bool shouldRepaint(covariant _ResumeCardWaves oldDelegate) => false;
}
