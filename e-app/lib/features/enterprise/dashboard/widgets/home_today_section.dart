import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/home_activity.dart';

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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.canvas.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(20),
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
                child: _MetricCard(kind: kind, metric: overview.metrics[kind]!),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          '今日累计 · 变化值对比昨日同期',
          style: TextStyle(fontSize: 10, color: AppColors.homeMuted),
        ),
        const SizedBox(height: 12),
        if (overview.briefs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              '今天暂无新的招聘动态',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.homeMuted, fontSize: 13),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 290 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.3;
              final label = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.campaign_outlined,
                    size: 25,
                    color: AppColors.homePrimary,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    compact ? '动态快讯' : '动态\n快讯',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppColors.homePrimary,
                    ),
                  ),
                ],
              );
              final rows = Column(
                children: [
                  for (final brief in overview.briefs)
                    _BriefRow(
                      brief: brief,
                      now: now,
                      onTap: () => onOpen(brief.latest),
                    ),
                ],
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
                  const SizedBox(width: 12),
                  Container(width: 1, height: 110, color: AppColors.homeBorder),
                  const SizedBox(width: 10),
                  Expanded(child: rows),
                ],
              );
            },
          ),
      ],
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.kind, required this.metric});
  final HomeActivityKind kind;
  final HomeTodayMetric metric;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 13),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [kind.background.withValues(alpha: .55), kind.background],
      ),
    ),
    child: Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(kind.icon, color: kind.color, size: 18),
              const SizedBox(width: 5),
              Text(
                kind.label,
                style: const TextStyle(fontSize: 11, color: AppColors.homeInk),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${metric.count}',
                key: ValueKey('home-today-${kind.value}'),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: kind.color,
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: '与昨日同一时刻相比',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.canvas.withValues(alpha: .8),
                    borderRadius: BorderRadius.circular(6),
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
      ],
    ),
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
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Icon(Icons.circle, size: 5, color: AppColors.homePrimary),
            ),
            const SizedBox(width: 8),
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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: AppColors.homeInk,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 65),
              child: Text(
                brief.latest.timeLabel(now),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.9,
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
