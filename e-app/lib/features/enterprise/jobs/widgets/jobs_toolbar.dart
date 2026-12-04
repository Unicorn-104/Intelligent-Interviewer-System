import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/job_sort.dart';

class JobsToolbar extends StatelessWidget {
  const JobsToolbar({
    super.key,
    required this.dimension,
    required this.ascending,
    required this.onSort,
    required this.onDefault,
    required this.onDepartments,
    this.department,
    this.departmentMenuOpen = false,
  });
  final JobSortDimension dimension;
  final bool ascending, departmentMenuOpen;
  final String? department;
  final ValueChanged<JobSortDimension> onSort;
  final VoidCallback onDefault;
  final ValueChanged<BuildContext> onDepartments;

  TextButton _order(JobSortDimension value) {
    final active = dimension == value;
    return TextButton(
      key: ValueKey('jobs-order-${value.name}'),
      onPressed: () => onSort(value),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        foregroundColor: active ? AppColors.interactive : AppColors.homeInk,
      ),
      child: Semantics(
        selected: active,
        label:
            '${value.label}，${active ? value.directionLabel(ascending) : '点击排序'}',
        excludeSemantics: true,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                value.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 5),
            SortDirectionArrows(ascending: active ? ascending : null),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final width = math.max(
          constraints.maxWidth,
          4 * (scale > 1.3 ? 78 * scale : 72.0),
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          key: const ValueKey('jobs-sort'),
                          onPressed: onDefault,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 46),
                            padding: EdgeInsets.zero,
                            foregroundColor:
                                dimension == JobSortDimension.defaultOrder
                                ? AppColors.interactive
                                : AppColors.homeInk,
                          ),
                          child: const Text(
                            '综合',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Builder(
                        builder: (buttonContext) => IconButton(
                          key: const ValueKey('jobs-department-open'),
                          tooltip: department == null
                              ? '筛选部门'
                              : '所属部门：$department',
                          alignment: Alignment.centerLeft,
                          onPressed: () => onDepartments(buttonContext),
                          style: IconButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: EdgeInsets.zero,
                            foregroundColor:
                                department != null || departmentMenuOpen
                                ? AppColors.interactive
                                : AppColors.homeMuted,
                          ),
                          icon: Icon(
                            departmentMenuOpen
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 17,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _order(JobSortDimension.published)),
                Expanded(child: _order(JobSortDimension.applicants)),
                Expanded(child: _order(JobSortDimension.salary)),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class SortDirectionArrows extends StatelessWidget {
  const SortDirectionArrows({super.key, required this.ascending});
  final bool? ascending;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(9, 15),
      painter: _DirectionPainter(ascending),
    ),
  );
}

class _DirectionPainter extends CustomPainter {
  const _DirectionPainter(this.ascending);
  final bool? ascending;
  @override
  void paint(Canvas canvas, Size size) {
    final up = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(0, 5)
      ..lineTo(size.width, 5)
      ..close();
    final down = Path()
      ..moveTo(0, 10)
      ..lineTo(size.width, 10)
      ..lineTo(size.width / 2, 15)
      ..close();
    canvas.drawPath(
      up,
      Paint()
        ..color = ascending == true
            ? AppColors.interactive
            : AppColors.homeSubtle.withValues(alpha: .6),
    );
    canvas.drawPath(
      down,
      Paint()
        ..color = ascending == false
            ? AppColors.interactive
            : AppColors.homeSubtle.withValues(alpha: .6),
    );
  }

  @override
  bool shouldRepaint(covariant _DirectionPainter oldDelegate) =>
      ascending != oldDelegate.ascending;
}
