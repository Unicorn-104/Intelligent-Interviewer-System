import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class HomeBriefEmptyState extends StatelessWidget {
  const HomeBriefEmptyState({
    super.key,
    this.title = '暂无新的招聘动态',
    this.message = '新的投递、面试与岗位动态\n会在这里汇总',
  });
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('home-brief-empty-state'),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.homeBlueSoft.withValues(alpha: .85),
          AppColors.canvas,
        ],
      ),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        const illustration = ExcludeSemantics(
          child: SizedBox(
            key: ValueKey('home-brief-empty-art'),
            width: 68,
            height: 60,
            child: CustomPaint(painter: _NewsIllustrationPainter()),
          ),
        );
        final stacked =
            constraints.maxWidth < 230 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final text = Column(
          crossAxisAlignment: stacked
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: stacked ? TextAlign.center : TextAlign.left,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: AppColors.homeInk,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              message,
              textAlign: stacked ? TextAlign.center : TextAlign.left,
              style: const TextStyle(
                fontSize: 11,
                height: 1.55,
                color: AppColors.homeMuted,
              ),
            ),
          ],
        );
        if (stacked) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [illustration, const SizedBox(height: 10), text],
          );
        }
        return Row(
          children: [
            illustration,
            const SizedBox(width: 12),
            Expanded(child: text),
          ],
        );
      },
    ),
  );
}

class _NewsIllustrationPainter extends CustomPainter {
  const _NewsIllustrationPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 96, size.height / 84);
    const blue = AppColors.homePrimary;
    canvas.drawCircle(
      const Offset(45, 41),
      34,
      Paint()..color = AppColors.homeSky.withValues(alpha: .6),
    );
    canvas.drawOval(
      const Rect.fromLTWH(16, 73, 68, 6),
      Paint()..color = blue.withValues(alpha: .07),
    );
    final paper = RRect.fromRectAndRadius(
      const Rect.fromLTWH(23, 13, 46, 56),
      const Radius.circular(8),
    );
    canvas.drawRRect(paper, Paint()..color = AppColors.canvas);
    canvas.drawRRect(
      paper,
      Paint()
        ..color = AppColors.homeBlue.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    void line(Offset from, Offset to, Color color, double width) =>
        canvas.drawLine(
          from,
          to,
          Paint()
            ..color = color
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
    line(const Offset(33, 28), const Offset(57, 28), AppColors.homeBlue, 3.5);
    line(const Offset(33, 39), const Offset(52, 39), AppColors.homeSky, 3);
    line(const Offset(33, 49), const Offset(48, 49), AppColors.homeSky, 3);
    final bubble = RRect.fromRectAndRadius(
      const Rect.fromLTWH(51, 48, 35, 24),
      const Radius.circular(9),
    );
    canvas.drawRRect(bubble, Paint()..color = blue);
    canvas.drawPath(
      Path()
        ..moveTo(57, 68)
        ..lineTo(57, 77)
        ..lineTo(66, 70)
        ..close(),
      Paint()..color = blue,
    );
    for (final x in [60.0, 68.5, 77.0]) {
      canvas.drawCircle(Offset(x, 60), 1.6, Paint()..color = AppColors.canvas);
    }
    canvas.drawCircle(
      const Offset(80, 25),
      3,
      Paint()..color = AppColors.homeBlue.withValues(alpha: .55),
    );
    canvas.drawCircle(
      const Offset(12, 53),
      2,
      Paint()..color = AppColors.homeBlue.withValues(alpha: .7),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NewsIllustrationPainter oldDelegate) => false;
}
