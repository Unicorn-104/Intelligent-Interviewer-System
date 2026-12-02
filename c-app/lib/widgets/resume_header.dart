import 'package:flutter/material.dart';

class ResumeHeader extends StatelessWidget {
  const ResumeHeader({super.key, required this.action});

  final Widget action;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(22) / 22;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: 90 * textScale.clamp(1, 1.8)),
      child: CustomPaint(
        painter: const _ResumeHeaderPainter(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '我的简历',
                  style: TextStyle(
                    color: Color(0xFF0C214C),
                    fontSize: 22,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              action,
            ],
          ),
        ),
      ),
    );
  }
}

class _ResumeHeaderPainter extends CustomPainter {
  const _ResumeHeaderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final skyline = Paint()..color = const Color(0x2690BFFF);
    for (var index = 0; index < 9; index++) {
      final x = size.width * 0.34 + index * size.width * 0.065;
      final height = 22.0 + (index * 17 % 34);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - height, size.width * 0.05, height),
          const Radius.circular(2),
        ),
        skyline,
      );
    }

    canvas.save();
    canvas.translate(size.width * 0.79, size.height * 0.49);
    canvas.skew(-0.16, 0);
    final backSheet = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-27, -26, 55, 65),
      const Radius.circular(5),
    );
    canvas.drawRRect(backSheet, Paint()..color = const Color(0x6688B8FF));
    canvas.translate(-6, -7);
    final sheet = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-27, -26, 55, 65),
      const Radius.circular(5),
    );
    canvas.drawShadow(
      Path()..addRRect(sheet),
      const Color(0x5585B6F5),
      5,
      false,
    );
    canvas.drawRRect(sheet, Paint()..color = const Color(0xEEFFFFFF));

    final blue = Paint()..color = const Color(0xFF438DFA);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-20, -18, 16, 18),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFDEEDFF),
    );
    canvas.drawCircle(const Offset(-12, -12), 3.5, blue);
    canvas.drawOval(const Rect.fromLTWH(-18, -8, 12, 7), blue);
    final line = Paint()
      ..color = const Color(0xFFCEE1FC)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 4; index++) {
      final y = 9.0 + index * 7;
      canvas.drawLine(Offset(-18, y), Offset(index.isEven ? 17 : 10, y), line);
    }
    canvas.drawLine(const Offset(3, -14), const Offset(18, -14), line);
    canvas.drawLine(const Offset(3, -6), const Offset(14, -6), line);
    canvas.restore();
    final fadeBounds = Rect.fromLTWH(0, size.height - 18, size.width, 18);
    canvas.drawRect(
      fadeBounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00FFFFFF), Colors.white],
        ).createShader(fadeBounds),
    );
  }

  @override
  bool shouldRepaint(covariant _ResumeHeaderPainter oldDelegate) => false;
}
