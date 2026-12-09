import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/home_activity.dart';
import 'home_brief_empty_state.dart';

extension HomeActivityVisuals on HomeActivityKind {
  Color get color => switch (this) {
    HomeActivityKind.application => AppColors.homePrimary,
    HomeActivityKind.interview => AppColors.homeSalaryOrange,
    HomeActivityKind.position => AppColors.accentPurple,
  };
  Color get background => switch (this) {
    HomeActivityKind.application => AppColors.homeBlueSoft,
    HomeActivityKind.interview => AppColors.homeOrangeSoft,
    HomeActivityKind.position => AppColors.homePurpleSoft,
  };
  IconData get icon => switch (this) {
    HomeActivityKind.application => Icons.person_add_alt_1_outlined,
    HomeActivityKind.interview => Icons.calendar_today_outlined,
    HomeActivityKind.position => Icons.work_outline_rounded,
  };
}

class HomeTodaySection extends StatelessWidget {
  const HomeTodaySection({
    super.key,
    required this.overview,
    required this.now,
    required this.onOpen,
  });
  final HomeTodayOverview overview;
  final DateTime now;
  final ValueChanged<HomeActivity> onOpen;

  @override
  Widget build(BuildContext context) {
    final latestBriefs = List<HomeActivityBrief>.of(overview.briefs)
      ..sort((a, b) {
        final byTime = b.latest.occurredAt.compareTo(a.latest.occurredAt);
        return byTime != 0 ? byTime : a.latest.id.compareTo(b.latest.id);
      });
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.canvas.withValues(alpha: .94),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.homeBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, kind) in HomeActivityKind.values.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  child: _MetricCard(
                    kind: kind,
                    metric: overview.metrics[kind]!,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _BriefFeed(
            briefs: latestBriefs.take(3).toList(),
            now: now,
            onOpen: onOpen,
          ),
        ],
      ),
    );
  }
}

class _BriefFeed extends StatelessWidget {
  const _BriefFeed({
    required this.briefs,
    required this.now,
    required this.onOpen,
  });
  final List<HomeActivityBrief> briefs;
  final DateTime now;
  final ValueChanged<HomeActivity> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (briefs.isEmpty) {
        return const SizedBox(
          key: ValueKey('home-briefs-viewport'),
          width: double.infinity,
          child: HomeBriefEmptyState(),
        );
      }
      final scaler = MediaQuery.textScalerOf(context);
      final compact = constraints.maxWidth < 260 || scaler.scale(1) > 1.3;
      final lineCount = scaler.scale(1) > 1.3 ? 2 : 1;
      final contentHeight = scaler.scale(12) * 1.45 * lineCount + 12;
      final rowHeight = contentHeight < 36 ? 36.0 : contentHeight;
      final labelChildren = <Widget>[
        Container(
          padding: const EdgeInsets.all(5),
          decoration: const BoxDecoration(
            color: AppColors.homeBlueSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.campaign_outlined,
            size: 21,
            color: AppColors.homePrimary,
          ),
        ),
        SizedBox(width: compact ? 6 : 0, height: compact ? 0 : 6),
        Text(
          '动态快讯',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: AppColors.homePrimary,
          ),
        ),
      ];
      final label = compact
          ? Row(mainAxisSize: MainAxisSize.min, children: labelChildren)
          : Column(mainAxisSize: MainAxisSize.min, children: labelChildren);
      final rows = SizedBox(
        key: const ValueKey('home-briefs-viewport'),
        width: double.infinity,
        child: CustomPaint(
          painter: _BriefTimelinePainter(
            rowHeight: rowHeight,
            count: briefs.length,
          ),
          child: Column(
            children: [
              for (final brief in briefs)
                SizedBox(
                  height: rowHeight,
                  child: _BriefRow(
                    brief: brief,
                    now: now,
                    onTap: () => onOpen(brief.latest),
                  ),
                ),
            ],
          ),
        ),
      );
      if (compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [label, const SizedBox(height: 8), rows],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: 50, child: label),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: rows,
            ),
          ),
        ],
      );
    },
  );
}

class _BriefTimelinePainter extends CustomPainter {
  const _BriefTimelinePainter({required this.rowHeight, required this.count});
  final double rowHeight;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    if (count < 2) return;
    final paint = Paint()
      ..color = AppColors.homeBlue.withValues(alpha: .65)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final end = rowHeight * (count - .5);
    for (var y = rowHeight / 2; y < end; y += 6) {
      final dashEnd = y + 3 < end ? y + 3 : end;
      canvas.drawLine(Offset(2.5, y), Offset(2.5, dashEnd), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BriefTimelinePainter oldDelegate) =>
      oldDelegate.rowHeight != rowHeight || oldDelegate.count != count;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.kind, required this.metric});
  final HomeActivityKind kind;
  final HomeTodayMetric metric;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final horizontal =
          constraints.maxWidth >= 100 &&
          MediaQuery.textScalerOf(context).scale(1) <= 1.1;
      final label = Text(
        kind.label,
        style: const TextStyle(
          fontSize: 11,
          height: 1.2,
          color: AppColors.homeInk,
        ),
      );
      final value = SizedBox(
        height: MediaQuery.textScalerOf(context).scale(26) * 1.1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${metric.count}',
                key: ValueKey('home-today-${kind.value}'),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  color: kind.color,
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: '与昨日同一时刻相比',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.canvas.withValues(alpha: .8),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '${metric.change > 0
                        ? '↑ +'
                        : metric.change < 0
                        ? '↓ '
                        : ''}${metric.change}',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: metric.change > 0
                          ? AppColors.homeSuccess
                          : AppColors.homeMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [kind.background.withValues(alpha: .55), kind.background],
          ),
        ),
        child: horizontal
            ? Row(
                children: [
                  Container(
                    width: 24,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.canvas.withValues(alpha: .45),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(kind.icon, color: kind.color, size: 20),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [label, const SizedBox(height: 5), value],
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(kind.icon, color: kind.color, size: 15),
                        const SizedBox(width: 3),
                        label,
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  value,
                ],
              ),
      );
    },
  );
}

class _BriefRow extends StatelessWidget {
  const _BriefRow({
    required this.brief,
    required this.now,
    required this.onTap,
  });
  final HomeActivityBrief brief;
  final DateTime now;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey('home-brief-${brief.latest.kind.value}'),
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.circle, size: 5, color: AppColors.homePrimary),
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: brief.latest.kind == HomeActivityKind.position
                          ? '发布 '
                          : '新增 ',
                    ),
                    TextSpan(
                      text: '${brief.count}',
                      style: const TextStyle(
                        color: AppColors.homePrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text:
                          ' ${brief.latest.kind.unit}，最新：${brief.latest.positionTitle}',
                    ),
                  ],
                ),
                maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.3
                    ? 2
                    : 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: AppColors.homeInk,
                ),
              ),
            ),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 65),
              child: Text(
                brief.latest.timeLabel(now),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.4,
                  color: AppColors.homeMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
