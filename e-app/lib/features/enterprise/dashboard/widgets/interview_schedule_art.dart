import 'package:flutter/material.dart';

/// Decorative layers contain no appointment information.
class InterviewScheduleBackdrop extends StatelessWidget {
  const InterviewScheduleBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFEAF2FF), Color(0xFFF8FAFF), Color(0xFFEDF4FF)],
      ),
    ),
    child: CustomPaint(painter: _ScheduleWavesPainter(), child: child),
  );
}

class _ScheduleWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height - 55)
      ..cubicTo(
        size.width * .35,
        size.height - 150,
        size.width * .48,
        size.height + 40,
        size.width,
        size.height - 45,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFFDCEAFF).withValues(alpha: .6),
    );
    final second = Path()
      ..moveTo(0, size.height - 20)
      ..cubicTo(
        size.width * .4,
        size.height + 25,
        size.width * .75,
        size.height - 110,
        size.width,
        size.height - 65,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      second,
      Paint()..color = const Color(0xFFCADFFF).withValues(alpha: .4),
    );
  }

  @override
  bool shouldRepaint(covariant _ScheduleWavesPainter oldDelegate) => false;
}

class InterviewScheduleArt extends StatelessWidget {
  const InterviewScheduleArt({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(72, 58),
      painter: _CalendarArtPainter(),
    ),
  );
}

class _CalendarArtPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 90, size.height / 72);
    canvas.rotate(.08);
    canvas.drawOval(
      const Rect.fromLTWH(12, 60, 67, 9),
      Paint()..color = const Color(0xFF2878F0).withValues(alpha: .07),
    );
    final rect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(20, 10, 59, 52),
      const Radius.circular(9),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0xFFD7E8FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(rect.outerRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(20, 10, 59, 17),
        const Radius.circular(6),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF66AEFF), Color(0xFF2878F0)],
        ).createShader(rect.outerRect),
    );
    final stroke = Paint()
      ..color = const Color(0xFF82B1F5)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(33, 5), const Offset(33, 17), stroke);
    canvas.drawLine(const Offset(65, 5), const Offset(65, 17), stroke);
    for (final x in [34.0, 49.0, 64.0]) {
      for (final y in [36.0, 48.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - 3, y - 3, 8, 6),
            const Radius.circular(2),
          ),
          Paint()..color = const Color(0xFFABCFFB),
        );
      }
    }
    canvas.drawCircle(const Offset(22, 49), 16, Paint()..color = Colors.white);
    canvas.drawCircle(
      const Offset(22, 49),
      12,
      Paint()..color = const Color(0xFF5AA5FF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(17, 49)
        ..lineTo(21, 53)
        ..lineTo(28, 45),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CalendarArtPainter oldDelegate) => false;
}
