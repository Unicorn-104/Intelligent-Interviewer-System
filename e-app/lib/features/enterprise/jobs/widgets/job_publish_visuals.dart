import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class JobPublishBackdrop extends StatelessWidget {
  const JobPublishBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.homeSky,
          AppColors.publishBackground,
          AppColors.profileSky,
        ],
        stops: [0, .45, 1],
      ),
    ),
    child: CustomPaint(painter: const _PageWaves(), child: child),
  );
}

class _PageWaves extends CustomPainter {
  const _PageWaves();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * .08)
      ..quadraticBezierTo(
        size.width * .17,
        size.height * .02,
        size.width * .35,
        0,
      )
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = AppColors.canvas.withValues(alpha: .25),
    );
    final lower = Path()
      ..moveTo(0, size.height * .82)
      ..cubicTo(
        size.width * .35,
        size.height * .86,
        size.width * .65,
        size.height * .99,
        size.width,
        size.height * .84,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      lower,
      Paint()..color = AppColors.canvas.withValues(alpha: .22),
    );
  }

  @override
  bool shouldRepaint(covariant _PageWaves oldDelegate) => false;
}

class JobPublishHero extends StatelessWidget {
  const JobPublishHero({
    super.key,
    required this.company,
    required this.title,
    required this.subtitle,
  });
  final String company, title, subtitle;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(
        colors: [
          AppColors.publishBlueDeep,
          AppColors.interactive,
          AppColors.loginBlueLight,
        ],
        stops: [0, .68, 1],
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.interactive.withValues(alpha: .12),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        if (MediaQuery.textScalerOf(context).scale(1) < 1.5)
          const Positioned(
            right: -3,
            bottom: -8,
            width: 114,
            height: 106,
            child: ExcludeSemantics(
              child: CustomPaint(painter: _GlassBuildings()),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 27,
                    height: 27,
                    decoration: BoxDecoration(
                      color: AppColors.canvas.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.business_outlined,
                      color: AppColors.canvas,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      company,
                      style: const TextStyle(
                        color: AppColors.canvas,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.canvas,
                  fontSize: 20,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.canvas.withValues(alpha: .9),
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _GlassBuildings extends CustomPainter {
  const _GlassBuildings();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 114, size.height / 106);
    final glow = Rect.fromLTWH(0, 0, 114, 106);
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.canvas.withValues(alpha: .12),
            AppColors.canvas.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    for (final (x, y, w) in [(11.0, 53.0, 28.0), (44.0, 18.0, 35.0)]) {
      final rect = Rect.fromLTWH(x, y, w, 110 - y);
      final front = Path()
        ..moveTo(x, y + 8)
        ..lineTo(x + w, y)
        ..lineTo(x + w, 110)
        ..lineTo(x, 110)
        ..close();
      canvas.drawPath(
        front,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.canvas.withValues(alpha: .88),
              AppColors.loginBlueLight.withValues(alpha: .28),
            ],
          ).createShader(rect),
      );
      final side = Path()
        ..moveTo(x + w, y)
        ..lineTo(x + w + 17, y + 9)
        ..lineTo(x + w + 17, 110)
        ..lineTo(x + w, 110)
        ..close();
      canvas.drawPath(
        side,
        Paint()..color = AppColors.homeBlueDeep.withValues(alpha: .24),
      );
      for (var r = 0; r < 5; r++) {
        for (var c = 0; c < 2; c++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 5 + c * 12, y + 13 + r * 16, 7, 10),
              const Radius.circular(1),
            ),
            Paint()..color = AppColors.interactive.withValues(alpha: .36),
          );
        }
      }
    }
    final orbit = Path()
      ..moveTo(2, 91)
      ..cubicTo(26, 91, 109, 44, 104, 36)
      ..quadraticBezierTo(101, 32, 91, 34);
    canvas.drawPath(
      orbit,
      Paint()
        ..color = AppColors.canvas.withValues(alpha: .52)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassBuildings oldDelegate) => false;
}

class JobPublishSection extends StatelessWidget {
  const JobPublishSection({
    super.key,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.children,
  });
  final String number, title, subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: AppColors.canvas.withValues(alpha: .96),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: AppColors.homeBlueDeep.withValues(alpha: .055),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(
      painter: const _SectionWave(),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 29,
                  height: 29,
                  decoration: BoxDecoration(
                    color: AppColors.publishBackground,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    switch (number) {
                      '01' => Icons.work_outline_rounded,
                      '02' => Icons.savings_outlined,
                      '03' => Icons.description_outlined,
                      _ => Icons.sell_outlined,
                    },
                    color: AppColors.interactive,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.profileSky,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    number,
                    style: const TextStyle(
                      color: AppColors.interactive,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.brandDeep,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.only(left: 37),
                child: Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 13),
            ...children,
          ],
        ),
      ),
    ),
  );
}

class _SectionWave extends CustomPainter {
  const _SectionWave();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .48, 0)
      ..cubicTo(size.width * .75, 56, size.width * .85, 42, size.width, 0)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.canvas.withValues(alpha: .1),
            AppColors.profileSky.withValues(alpha: .75),
          ],
        ).createShader(Rect.fromLTWH(size.width * .4, 0, size.width * .6, 60)),
    );
  }

  @override
  bool shouldRepaint(covariant _SectionWave oldDelegate) => false;
}
