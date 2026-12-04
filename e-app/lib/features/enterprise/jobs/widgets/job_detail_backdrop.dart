import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

/// 仅绘制岗位详情页底层背景，不参与内容排版和点击。
class JobDetailBackdrop extends StatelessWidget {
  const JobDetailBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.homeSky,
          AppColors.profileSky,
          AppColors.publishBackground,
        ],
        stops: [0, .55, 1],
      ),
    ),
    child: CustomPaint(painter: const _DetailAmbientPainter(), child: child),
  );
}

class _DetailAmbientPainter extends CustomPainter {
  const _DetailAmbientPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Rect.fromCircle(
      center: Offset(-size.width * .05, -60),
      radius: size.width * .58,
    );
    canvas.drawOval(
      corner,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.homeBlue.withValues(alpha: .18),
            AppColors.homeBlue.withValues(alpha: .025),
          ],
        ).createShader(corner),
    );
    final top = Path()
      ..moveTo(size.width, size.height * .075)
      ..lineTo(size.width * .48, size.height * .24)
      ..quadraticBezierTo(
        size.width * .8,
        size.height * .2,
        size.width,
        size.height * .22,
      )
      ..close();
    canvas.drawPath(
      top,
      Paint()..color = AppColors.homeBlue.withValues(alpha: .07),
    );
    final lower = Path()
      ..moveTo(0, size.height * .82)
      ..cubicTo(
        size.width * .3,
        size.height * .75,
        size.width * .7,
        size.height * .94,
        size.width,
        size.height * .83,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      lower,
      Paint()..color = AppColors.canvas.withValues(alpha: .24),
    );
  }

  @override
  bool shouldRepaint(covariant _DetailAmbientPainter oldDelegate) => false;
}
