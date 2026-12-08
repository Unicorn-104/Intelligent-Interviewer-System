import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

/// 笔试管理页的浅蓝渐变底，参考题库设计稿的柔和环境光。
class ExamManagementBackground extends StatelessWidget {
  const ExamManagementBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF9FBFF), Color(0xFFEAF3FF), Color(0xFFF7FAFF)],
          stops: [0, .55, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            top: -120,
            right: -90,
            child: _AmbientBlob(size: 300, color: Color(0x337FB2FF)),
          ),
          const Positioned(
            top: 120,
            left: -120,
            child: _AmbientBlob(size: 260, color: Color(0x1F8ED0FF)),
          ),
          const Positioned(
            bottom: -140,
            right: 20,
            child: _AmbientBlob(size: 280, color: Color(0x1F6DA9FF)),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientBlob extends StatelessWidget {
  const _AmbientBlob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

/// 题库筛选入口的实心漏斗，贴近设计稿的蓝色筛选图标。
class ExamFilterFunnel extends StatelessWidget {
  const ExamFilterFunnel({
    super.key,
    this.color = AppColors.interactive,
    this.size = 26,
  });

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _FunnelPainter(color));
}

class _FunnelPainter extends CustomPainter {
  const _FunnelPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 28, size.height / 28);
    final path = Path()
      ..moveTo(4.5, 3.5)
      ..lineTo(23.5, 3.5)
      ..quadraticBezierTo(25.5, 3.5, 25.1, 5.8)
      ..lineTo(24.7, 8.3)
      ..quadraticBezierTo(24.5, 9.2, 23.6, 10.2)
      ..lineTo(17.8, 16.2)
      ..quadraticBezierTo(17.3, 16.8, 17.2, 17.8)
      ..lineTo(16.5, 22.2)
      ..quadraticBezierTo(16.3, 23, 15.6, 23.5)
      ..lineTo(12, 25.6)
      ..quadraticBezierTo(11.2, 26.1, 11.1, 24.9)
      ..lineTo(10.3, 18)
      ..quadraticBezierTo(10.2, 16.9, 9.6, 16.3)
      ..lineTo(3.9, 10.3)
      ..quadraticBezierTo(3, 9.4, 2.9, 8.3)
      ..lineTo(2.6, 5.8)
      ..quadraticBezierTo(2.3, 3.5, 4.5, 3.5)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FunnelPainter oldDelegate) =>
      oldDelegate.color != color;
}
