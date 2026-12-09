import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../home_models.dart';

enum InterviewScheduleFilter {
  all('全部', Icons.layers_outlined),
  pending('待面试', Icons.schedule_rounded),
  confirmed('已确认', Icons.check_circle_outline_rounded),
  completed('已完成', Icons.task_alt_rounded),
  cancelled('已取消', Icons.cancel_outlined),
  expired('已失效', Icons.event_busy_outlined);

  const InterviewScheduleFilter(this.label, this.icon);
  final String label;
  final IconData icon;

  bool matches(HomeInterview item, DateTime now) => switch (this) {
    all => true,
    pending => item.status == 0 && !item.isExpiredAt(now),
    confirmed => item.status == 1 && !item.isExpiredAt(now),
    completed => item.status == 3,
    cancelled => item.status == 2,
    expired => item.isExpiredAt(now),
  };
}

class InterviewScheduleFilters extends StatelessWidget {
  const InterviewScheduleFilters({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final InterviewScheduleFilter selected;
  final ValueChanged<InterviewScheduleFilter> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final filter in InterviewScheduleFilter.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Semantics(
              selected: selected == filter,
              button: true,
              child: Material(
                color: Colors.transparent,
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: selected == filter
                        ? const LinearGradient(
                            colors: [Color(0xFF319AFF), Color(0xFF2878F0)],
                          )
                        : null,
                    color: selected == filter
                        ? null
                        : AppColors.canvas.withValues(alpha: .75),
                    border: Border.all(
                      color: selected == filter
                          ? const Color(0xFF2878F0)
                          : const Color(0xFFDCE8FF),
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: InkWell(
                    key: ValueKey('schedule-filter-${filter.name}'),
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => onSelected(filter),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            filter.icon,
                            size: 18,
                            color: selected == filter
                                ? Colors.white
                                : AppColors.homePrimary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            filter.label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: selected == filter
                                  ? Colors.white
                                  : AppColors.homeBlueDeep,
                            ),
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
}
