import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class ProfileHomeBackdrop extends StatelessWidget {
  const ProfileHomeBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.profileSky,
          AppColors.profileBackground,
          AppColors.profileSky,
        ],
        stops: [0, .6, 1],
      ),
    ),
    child: child,
  );
}

class ProfileHomeHeader extends StatelessWidget {
  const ProfileHomeHeader({super.key, required this.onSettings});
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        right: 52,
        bottom: 0,
        width: 130,
        height: 76,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: CustomPaint(painter: _ProfileCityPainter()),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 14, 14),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                '我的',
                style: TextStyle(
                  color: AppColors.brandDeep,
                  fontSize: 26,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              key: const Key('profile-settings'),
              tooltip: '设置',
              onPressed: onSettings,
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: AppColors.brandDeep,
              ),
              icon: const Icon(Icons.settings_outlined, size: 26),
            ),
          ],
        ),
      ),
    ],
  );
}

class ProfileIdentityWave extends CustomPainter {
  const ProfileIdentityWave();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .38, size.height)
      ..cubicTo(
        size.width * .67,
        size.height * 1.02,
        size.width * .62,
        size.height * .55,
        size.width,
        size.height * .7,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          colors: [AppColors.profileBackground, AppColors.profileCardWave],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant ProfileIdentityWave oldDelegate) => false;
}

class _ProfileCityPainter extends CustomPainter {
  const _ProfileCityPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 130, size.height / 76);
    for (final (x, y, width) in [
      (4.0, 48.0, 25.0),
      (33.0, 30.0, 29.0),
      (69.0, 5.0, 36.0),
    ]) {
      final face = Path()
        ..moveTo(x, y + 10)
        ..lineTo(x + width, y)
        ..lineTo(x + width, 76)
        ..lineTo(x, 76)
        ..close();
      canvas.drawPath(
        face,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.homeBlue.withValues(alpha: .36),
              AppColors.homeBlue.withValues(alpha: .04),
            ],
          ).createShader(Rect.fromLTWH(x, y, width, 76 - y)),
      );
      final side = Path()
        ..moveTo(x + width, y)
        ..lineTo(x + width + 17, y + 9)
        ..lineTo(x + width + 17, 76)
        ..lineTo(x + width, 76)
        ..close();
      canvas.drawPath(
        side,
        Paint()..color = AppColors.homeBlue.withValues(alpha: .06),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ProfileCityPainter oldDelegate) => false;
}
