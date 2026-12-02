import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../home_models.dart';

class HomeStatsSection extends StatelessWidget {
  const HomeStatsSection({super.key, required this.stats});
  final HomeStats stats;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      border: Border.all(color: AppColors.homeBorder),
      borderRadius: BorderRadius.circular(20),
    ),
    child: IntrinsicHeight(
      child: Row(
        children: [
          for (final (index, entry) in stats.values.indexed) ...[
            if (index > 0)
              const VerticalDivider(
                width: 1,
                color: AppColors.homeBorder,
                indent: 8,
                endIndent: 8,
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      '${entry.$2 ?? '—'}',
                      key: ValueKey('home-stat-${entry.$1}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 30,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                        color: index == 0
                            ? AppColors.homePrimary
                            : AppColors.homeInk,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            switch (index) {
                              0 => Icons.work_outline_rounded,
                              1 => Icons.calendar_today_outlined,
                              _ => Icons.task_alt_rounded,
                            },
                            size: 13,
                            color: AppColors.homeMuted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            entry.$1,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.homeMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
