import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

abstract final class HomeVisuals {
  static const radius = 18.0;
  static const shadow = BoxShadow(
    color: Color(0x092B5A9E),
    blurRadius: 20,
    offset: Offset(0, 6),
  );
  static const title = TextStyle(
    color: AppColors.ink,
    fontSize: 19,
    fontWeight: FontWeight.w700,
  );
}

class HomeGreeting extends StatelessWidget {
  const HomeGreeting({
    super.key,
    required this.name,
    required this.unreadCount,
    required this.onMessages,
  });

  final String name;
  final int unreadCount;
  final VoidCallback onMessages;

  @override
  Widget build(BuildContext context) {
    final displayName = name.trim().isEmpty ? '求职者' : name.trim();
    final textScaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: math.max(
        90.0,
        textScaler.scale(25) * 1.35 + 4 + textScaler.scale(14) * 1.4 + 24,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0, 0.12, 0.6, 1],
                ).createShader(bounds),
                child: Image.asset(
                  'assets/images/home-header-reference.png',
                  fit: BoxFit.cover,
                  alignment: Alignment.centerRight,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 14,
            top: 0,
            bottom: 0,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '你好，$displayName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 25,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '发现更适合你的好工作',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.bodySoft,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.center,
                  widthFactor: 1,
                  child: IconButton(
                    tooltip: '消息',
                    onPressed: onMessages,
                    color: AppColors.body,
                    icon: Badge(
                      isLabelVisible: unreadCount > 0,
                      backgroundColor: AppColors.red,
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HomeSearchEntry extends StatelessWidget {
  const HomeSearchEntry({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const StadiumBorder(side: BorderSide(color: AppColors.interactive)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 5, 5, 5),
        child: Row(
          children: [
            const Icon(
              Icons.search_rounded,
              color: AppColors.bodySoft,
              size: 24,
            ),
            const SizedBox(width: 9),
            const Expanded(
              child: Text(
                '搜索职位 / 公司 / 关键词',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.bodySoft, fontSize: 13),
              ),
            ),
            const SizedBox(width: 6),
            Ink(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
              decoration: const ShapeDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.blue, AppColors.interactive],
                ),
                shape: StadiumBorder(),
              ),
              child: const Text(
                '搜索',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class HomeOpportunityBanner extends StatelessWidget {
  const HomeOpportunityBanner({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '高薪热招，查看高薪职位',
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(HomeVisuals.radius),
        boxShadow: const [HomeVisuals.shadow],
      ),
      child: Material(
        borderRadius: BorderRadius.circular(HomeVisuals.radius),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.interactive,
                AppColors.blue,
                Color(0xFF7BBEFF),
              ],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _OpportunityArtPainter()),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '高薪热招',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          fontStyle: FontStyle.italic,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        '发现优质岗位 · 开启新机遇',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 6, 9, 6),
                        decoration: const ShapeDecoration(
                          color: Colors.white,
                          shape: StadiumBorder(),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '立即查看',
                              style: TextStyle(
                                color: AppColors.interactive,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 17,
                              color: AppColors.interactive,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class HomeSectionHeading extends StatelessWidget {
  const HomeSectionHeading({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        height: 18,
        width: 4,
        decoration: BoxDecoration(
          color: AppColors.interactive,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 9),
      Expanded(child: Text(title, style: HomeVisuals.title)),
      if (action != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.bodySoft,
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 44),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(action!, style: const TextStyle(fontSize: 12)),
              const Icon(Icons.chevron_right_rounded, size: 18),
            ],
          ),
        ),
    ],
  );
}

class _OpportunityArtPainter extends CustomPainter {
  const _OpportunityArtPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas.drawCircle(
      Offset(size.width - 20, -30),
      90,
      paint..color = Colors.white.withValues(alpha: 0.10),
    );
    canvas.drawCircle(
      Offset(size.width - 30, size.height + 65),
      135,
      paint..color = Colors.white.withValues(alpha: 0.07),
    );
    final scale = math.min(size.width / 360, 1.2);
    canvas.save();
    canvas.translate(size.width - 147 * scale, size.height / 2 - 68 * scale);
    canvas.scale(scale);
    // The skyline, offer sheet and briefcase are decorative vector artwork.
    for (var i = 0; i < 4; i++) {
      final rect = Rect.fromLTWH(i * 28.0, 65 - (i % 2) * 20, 23, 75);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        paint..color = Colors.white.withValues(alpha: 0.11),
      );
      for (var y = 0; y < 3; y++) {
        canvas.drawRect(
          Rect.fromLTWH(i * 28.0 + 6, rect.top + 8 + y * 12, 5, 5),
          paint..color = Colors.white.withValues(alpha: 0.17),
        );
      }
    }
    canvas.save();
    canvas.translate(51, 15);
    canvas.rotate(0.16);
    final sheet = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 77, 104),
      const Radius.circular(9),
    );
    canvas.drawShadow(Path()..addRRect(sheet), AppColors.brand, 6, false);
    canvas.drawRRect(sheet, paint..color = const Color(0xFFB9DDFF));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3, 3, 70, 97),
        const Radius.circular(7),
      ),
      paint..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(20, -4, 40, 12),
        const Radius.circular(3),
      ),
      paint
        ..shader = const LinearGradient(
          colors: [Color(0xFF8AC6FF), AppColors.interactive],
        ).createShader(const Rect.fromLTWH(20, -4, 40, 12)),
    );
    paint.shader = null;
    final label = TextPainter(
      text: const TextSpan(
        text: 'OFFER',
        style: TextStyle(
          color: AppColors.interactive,
          fontSize: 14,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, const Offset(12, 19));
    for (var i = 0; i < 3; i++) {
      final y = 49.0 + i * 16;
      canvas.drawPath(
        Path()
          ..moveTo(12, y)
          ..lineTo(15, y + 3)
          ..lineTo(20, y - 3),
        paint
          ..color = AppColors.interactive
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      canvas.drawLine(
        Offset(28, y),
        Offset(i == 2 ? 50 : 61, y),
        paint
          ..color = AppColors.hairline
          ..strokeWidth = 4,
      );
    }
    canvas.restore();
    paint.style = PaintingStyle.fill;
    canvas.save();
    canvas.translate(77, 90);
    canvas.rotate(0.09);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(19, -10, 30, 24),
        const Radius.circular(6),
      ),
      paint
        ..color = AppColors.interactive
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    paint.style = PaintingStyle.fill;
    final bag = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 68, 47),
      const Radius.circular(9),
    );
    canvas.drawShadow(Path()..addRRect(bag), AppColors.brand, 5, false);
    canvas.drawRRect(
      bag,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF73B7FF), AppColors.interactive, AppColors.brand],
        ).createShader(bag.outerRect),
    );
    paint.shader = null;
    canvas.drawLine(
      const Offset(4, 19),
      const Offset(64, 19),
      paint
        ..color = Colors.white.withValues(alpha: 0.25)
        ..strokeWidth = 1.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(29, 15, 10, 10),
        const Radius.circular(2),
      ),
      paint..color = const Color(0xFFB9DDFF),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OpportunityArtPainter oldDelegate) => false;
}
