import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/home_activity.dart';
import 'home_activity_art.dart';
import 'home_today_section.dart';

class HomeActivityGroupHeading extends StatelessWidget {
  const HomeActivityGroupHeading({
    super.key,
    required this.label,
    required this.count,
    this.earlier = false,
  });
  final String label;
  final int count;
  final bool earlier;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
    child: Row(
      children: [
        Icon(
          earlier ? Icons.schedule_rounded : Icons.event_outlined,
          size: 21,
          color: AppColors.homePrimary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$label（$count）',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.homeInk,
            ),
          ),
        ),
      ],
    ),
  );
}

class HomeActivityTimelineCard extends StatelessWidget {
  const HomeActivityTimelineCard({
    super.key,
    required this.activity,
    required this.timeLabel,
    required this.onOpen,
    required this.isLast,
  });
  final HomeActivity activity;
  final String timeLabel;
  final VoidCallback onOpen;
  final bool isLast;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final compact = constraints.maxWidth < 310 || largeText;
        final tag = Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: activity.kind.background,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            activity.kind.label,
            style: TextStyle(
              fontSize: 10,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: activity.kind.color,
            ),
          ),
        );
        final time = Text(
          timeLabel,
          style: const TextStyle(
            fontSize: 10,
            height: 1.4,
            color: AppColors.homeMuted,
          ),
        );
        final headline = switch (activity.kind) {
          HomeActivityKind.application => '新增 1 份投递',
          HomeActivityKind.interview => '新增 1 场面试',
          HomeActivityKind.position => '新发布 1 个岗位',
        };
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 16,
                child: ExcludeSemantics(
                  child: CustomPaint(painter: _ActivityRailPainter(isLast)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: Ink(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.canvas),
                        gradient: LinearGradient(
                          colors: [
                            AppColors.canvas,
                            activity.kind.background.withValues(alpha: .42),
                          ],
                        ),
                      ),
                      child: InkWell(
                        key: ValueKey('activity-${activity.id}'),
                        onTap: onOpen,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: compact ? 38 : 52,
                                height: compact ? 44 : 58,
                                child: HomeActivityArt(kind: activity.kind),
                              ),
                              SizedBox(width: compact ? 8 : 12),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (compact)
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          tag,
                                          const SizedBox(height: 5),
                                          time,
                                        ],
                                      )
                                    else
                                      Row(
                                        children: [
                                          tag,
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Align(
                                              alignment: Alignment.centerRight,
                                              child: time,
                                            ),
                                          ),
                                        ],
                                      ),
                                    const SizedBox(height: 5),
                                    Text(
                                      headline,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        height: 1.3,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.homeInk,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(top: 1),
                                          child: Icon(
                                            Icons.work_outline_rounded,
                                            size: 13,
                                            color: AppColors.homeMuted,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            activity.positionTitle,
                                            maxLines: largeText ? 2 : 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              height: 1.45,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 19,
                                color: AppColors.homeBlueDeep,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _ActivityRailPainter extends CustomPainter {
  const _ActivityRailPainter(this.isLast);
  final bool isLast;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(8, (size.height - 8) / 2);
    canvas.drawLine(
      const Offset(8, 0),
      Offset(8, isLast ? center.dy : size.height),
      Paint()
        ..color = AppColors.homeBlue.withValues(alpha: .25)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      center,
      4.5,
      Paint()..color = AppColors.homeBlue.withValues(alpha: .3),
    );
    canvas.drawCircle(center, 3, Paint()..color = AppColors.homeBlue);
    canvas.drawCircle(
      center,
      3.8,
      Paint()
        ..color = AppColors.canvas
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _ActivityRailPainter oldDelegate) =>
      oldDelegate.isLast != isLast;
}
