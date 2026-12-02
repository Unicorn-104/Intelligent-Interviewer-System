import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

/// Native artwork stays sharp at every display size and carries no business data.
class HomeRecruitingArt extends StatelessWidget {
  const HomeRecruitingArt({super.key, this.calendar = false});
  final bool calendar;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(painter: _WorkspacePainter(calendar: calendar)),
  );
}

class _WorkspacePainter extends CustomPainter {
  const _WorkspacePainter({required this.calendar});
  final bool calendar;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 160);
    const blue = AppColors.homePrimary;
    const white = AppColors.canvas;
    const pale = AppColors.homeBlueSoft;
    void line(Offset from, Offset to, Color color, double width) {
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    void card(Rect rect, double radius, Color color, {bool shadow = false}) {
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      if (shadow) {
        canvas.drawShadow(
          Path()..addRRect(shape),
          blue.withValues(alpha: .12),
          8,
          false,
        );
      }
      canvas.drawRRect(shape, Paint()..color = color);
    }

    void avatar(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = color.withValues(alpha: .09),
      );
      canvas.drawCircle(
        center + Offset(0, -radius * .23),
        radius * .25,
        Paint()..color = color,
      );
      final body = Rect.fromCenter(
        center: center + Offset(0, radius * .37),
        width: radius,
        height: radius * .5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(body, Radius.circular(radius * .25)),
        Paint()..color = color,
      );
    }

    if (calendar) {
      card(const Rect.fromLTWH(29, 12, 122, 136), 34, pale);
      final outline = Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(57, 50, 66, 61),
          const Radius.circular(10),
        ),
        outline,
      );
      line(const Offset(57, 67), const Offset(123, 67), blue, 4);
      line(const Offset(73, 42), const Offset(73, 56), blue, 4);
      line(const Offset(107, 42), const Offset(107, 56), blue, 4);
      line(const Offset(77, 86), const Offset(87, 96), blue, 4);
      line(const Offset(87, 96), const Offset(105, 79), blue, 4);
    } else {
      canvas.drawCircle(
        const Offset(106, 77),
        65,
        Paint()..color = white.withValues(alpha: .28),
      );
      canvas.drawCircle(
        const Offset(106, 77),
        59,
        Paint()
          ..color = blue.withValues(alpha: .10)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.save();
      canvas.translate(97, 74);
      canvas.rotate(-.1);
      card(const Rect.fromLTWH(-50, -47, 105, 96), 14, white, shadow: true);
      avatar(const Offset(-23, -17), 16, blue);
      line(
        const Offset(2, -24),
        const Offset(33, -24),
        blue.withValues(alpha: .8),
        4,
      );
      line(const Offset(2, -13), const Offset(24, -13), AppColors.homeSky, 4);
      line(const Offset(-30, 12), const Offset(33, 12), AppColors.homeSky, 4);
      line(
        const Offset(-30, 24),
        const Offset(11, 24),
        AppColors.homeBlueSoft,
        4,
      );
      canvas.restore();
      card(const Rect.fromLTWH(75, 108, 91, 35), 11, blue, shadow: true);
      avatar(const Offset(93, 125), 10, white);
      line(
        const Offset(111, 121),
        const Offset(148, 121),
        white.withValues(alpha: .9),
        3,
      );
      line(
        const Offset(111, 130),
        const Offset(136, 130),
        white.withValues(alpha: .45),
        3,
      );
      card(const Rect.fromLTWH(24, 27, 32, 32), 10, white, shadow: true);
      line(const Offset(33, 43), const Offset(39, 48), blue, 2.5);
      line(const Offset(39, 48), const Offset(48, 37), blue, 2.5);
      canvas.drawCircle(
        const Offset(158, 54),
        4,
        Paint()..color = blue.withValues(alpha: .35),
      );
      line(
        const Offset(144, 22),
        const Offset(144, 32),
        blue.withValues(alpha: .45),
        2,
      );
      line(
        const Offset(139, 27),
        const Offset(149, 27),
        blue.withValues(alpha: .45),
        2,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WorkspacePainter oldDelegate) =>
      oldDelegate.calendar != calendar;
}
