import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/home_activity.dart';

/// Decorative vector artwork; activity data is rendered by the card itself.
class HomeActivityArt extends StatelessWidget {
  const HomeActivityArt({super.key, this.kind});
  final HomeActivityKind? kind;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(painter: _ActivityArtPainter(kind)));
}

class _ActivityArtPainter extends CustomPainter {
  const _ActivityArtPainter(this.kind);
  final HomeActivityKind? kind;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 140, size.height / 120);
    final color = switch (kind) {
      HomeActivityKind.position => AppColors.accentPurple,
      HomeActivityKind.interview => AppColors.homeSalaryOrange,
      _ => AppColors.homePrimary,
    };
    void panel(
      Rect rect,
      double radius,
      List<Color> colors, {
      bool shadow = false,
    }) {
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      if (shadow) {
        canvas.drawShadow(
          Path()..addRRect(shape),
          color.withValues(alpha: .16),
          5,
          false,
        );
      }
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ).createShader(rect),
      );
    }

    void line(Offset a, Offset b, Color c, double width) => canvas.drawLine(
      a,
      b,
      Paint()
        ..color = c
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    void plus(Offset center, Color c) {
      canvas.drawCircle(center, 15, Paint()..color = AppColors.canvas);
      canvas.drawCircle(
        center,
        13,
        Paint()
          ..shader = LinearGradient(
            colors: [Color.lerp(c, AppColors.canvas, .28)!, c],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(Rect.fromCircle(center: center, radius: 13)),
      );
      line(
        center - const Offset(6, 0),
        center + const Offset(6, 0),
        AppColors.canvas,
        2.5,
      );
      line(
        center - const Offset(0, 6),
        center + const Offset(0, 6),
        AppColors.canvas,
        2.5,
      );
    }

    void document() {
      panel(const Rect.fromLTWH(35, 16, 65, 87), 10, [
        AppColors.canvas,
        const Color(0xFFE5F0FF),
      ], shadow: true);
      panel(const Rect.fromLTWH(46, 10, 43, 12), 4, [
        AppColors.homeSky,
        AppColors.homeBlue,
      ]);
      canvas.drawCircle(
        const Offset(52, 43),
        10,
        Paint()..color = AppColors.homeBlueSoft,
      );
      canvas.drawCircle(
        const Offset(52, 40),
        4,
        Paint()..color = AppColors.homeBlue,
      );
      panel(const Rect.fromLTWH(46, 46, 12, 6), 3, [
        AppColors.homeBlue,
        AppColors.homeBlue,
      ]);
      line(const Offset(68, 39), const Offset(88, 39), AppColors.homeSky, 4);
      line(const Offset(68, 48), const Offset(82, 48), AppColors.homeSky, 3);
      for (final y in [66.0, 81.0]) {
        line(Offset(47, y), Offset(50, y + 3), AppColors.homeBlue, 2.5);
        line(Offset(50, y + 3), Offset(55, y - 3), AppColors.homeBlue, 2.5);
        line(Offset(64, y), Offset(87, y), AppColors.homeSky, 3.5);
      }
    }

    void briefcase(Color c) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(49, 26, 39, 24),
          const Radius.circular(7),
        ),
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
      panel(const Rect.fromLTWH(24, 44, 91, 60), 13, [
        Color.lerp(c, AppColors.canvas, .5)!,
        c,
      ], shadow: true);
      panel(const Rect.fromLTWH(24, 44, 91, 29), 10, [
        Color.lerp(c, AppColors.canvas, .25)!,
        c,
      ]);
      panel(const Rect.fromLTWH(63, 67, 14, 12), 3, [
        AppColors.canvas,
        AppColors.homeSky,
      ]);
    }

    canvas.drawOval(
      const Rect.fromLTWH(15, 12, 110, 100),
      Paint()..color = color.withValues(alpha: .055),
    );
    canvas.drawOval(
      const Rect.fromLTWH(25, 104, 90, 7),
      Paint()..color = color.withValues(alpha: .075),
    );
    switch (kind) {
      case null:
        canvas.save();
        canvas.translate(-13, -2);
        document();
        canvas.restore();
        canvas.save();
        canvas.translate(46, 39);
        canvas.scale(.75);
        briefcase(AppColors.homePrimary);
        canvas.restore();
      case HomeActivityKind.application:
        document();
        plus(const Offset(104, 94), AppColors.homeSuccess);
      case HomeActivityKind.position:
        briefcase(color);
        plus(const Offset(109, 98), color);
      case HomeActivityKind.interview:
        panel(const Rect.fromLTWH(30, 29, 80, 72), 12, [
          AppColors.canvas,
          const Color(0xFFFFF1DF),
        ], shadow: true);
        panel(const Rect.fromLTWH(30, 29, 80, 23), 10, [
          const Color(0xFFFFC580),
          color,
        ]);
        for (final x in [49.0, 89.0]) {
          line(Offset(x, 20), Offset(x, 37), color, 5);
        }
        for (final x in [48.0, 68.0, 88.0]) {
          for (final y in [67.0, 84.0]) {
            canvas.drawCircle(
              Offset(x, y),
              3,
              Paint()..color = color.withValues(alpha: .4),
            );
          }
        }
        plus(const Offset(109, 98), color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ActivityArtPainter oldDelegate) =>
      oldDelegate.kind != kind;
}
