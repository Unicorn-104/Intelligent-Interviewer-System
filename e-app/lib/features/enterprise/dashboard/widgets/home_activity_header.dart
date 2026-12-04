import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/home_activity.dart';
import 'home_activity_art.dart';

class HomeActivityHeader extends StatelessWidget {
  const HomeActivityHeader({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
      return ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 80,
          minWidth: constraints.maxWidth,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: CustomPaint(painter: _HeaderBackdropPainter()),
              ),
            ),
            Positioned(
              right: 8,
              top: 0,
              width: 104,
              height: 78,
              child: Opacity(
                opacity: largeText ? .14 : 1,
                child: const HomeActivityArt(),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(54, 14, largeText ? 16 : 112, 16),
              child: const Text(
                '招聘动态',
                style: TextStyle(
                  fontSize: 22,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: AppColors.homeInk,
                ),
              ),
            ),
            Positioned(
              left: 8,
              top: 8,
              child: IconButton(
                tooltip: '返回',
                onPressed: onBack,
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.homeInk,
                  size: 24,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class HomeActivityFilters extends StatelessWidget {
  const HomeActivityFilters({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final HomeActivityKind? selected;
  final ValueChanged<HomeActivityKind?> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16),
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: AppColors.canvas.withValues(alpha: .85),
      borderRadius: BorderRadius.circular(20),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final vertical =
            !largeText &&
            (constraints.maxWidth < 330 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.1);
        Widget button(HomeActivityKind? kind, String label, IconData icon) {
          final active = selected == kind;
          final foreground = active ? AppColors.canvas : AppColors.homeInk;
          final content = <Widget>[
            Icon(
              icon,
              size: 17,
              color: active ? AppColors.canvas : AppColors.homePrimary,
            ),
            SizedBox(width: vertical ? 0 : 5, height: vertical ? 5 : 0),
            if (vertical)
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              )
            else
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
          ];
          return Semantics(
            selected: active,
            button: true,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: active
                      ? const LinearGradient(
                          colors: [Color(0xFF3995FF), AppColors.homePrimary],
                        )
                      : null,
                  color: active ? null : AppColors.canvas.withValues(alpha: .7),
                  border: Border.all(
                    color: active
                        ? AppColors.homePrimary
                        : AppColors.homeBorder,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: InkWell(
                  key: ValueKey('activity-filter-${kind?.value ?? 'all'}'),
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => onSelected(kind),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 10,
                    ),
                    child: vertical
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: content,
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: content,
                          ),
                  ),
                ),
              ),
            ),
          );
        }

        final filters = <Widget>[
          button(null, '全部', Icons.layers_outlined),
          button(
            HomeActivityKind.application,
            '投递',
            Icons.person_add_alt_1_outlined,
          ),
          button(
            HomeActivityKind.interview,
            '面试',
            Icons.calendar_today_outlined,
          ),
          button(HomeActivityKind.position, '发布岗位', Icons.work_outline_rounded),
        ];
        if (largeText) {
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final filter in filters)
                SizedBox(width: (constraints.maxWidth - 8) / 2, child: filter),
            ],
          );
        }
        return Row(
          children: [
            for (final (index, filter) in filters.indexed) ...[
              if (index > 0) const SizedBox(width: 6),
              Expanded(child: filter),
            ],
          ],
        );
      },
    ),
  );
}

class _HeaderBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wave = Path()
      ..moveTo(size.width * .3, size.height)
      ..cubicTo(
        size.width * .65,
        size.height * .9,
        size.width * .6,
        size.height * .2,
        size.width,
        0,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      wave,
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.homeSky.withValues(alpha: .35),
            AppColors.homeBlue.withValues(alpha: .2),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _HeaderBackdropPainter oldDelegate) => false;
}
