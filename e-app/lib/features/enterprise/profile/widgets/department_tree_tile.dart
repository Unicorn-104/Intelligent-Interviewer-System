import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import 'department_tree.dart';

/// Full-width, single-action directory row. No edit or delete targets in the list.
class DepartmentListTile extends StatelessWidget {
  const DepartmentListTile({
    super.key,
    required this.department,
    required this.onTap,
    this.path,
    this.detailStyle = false,
  });
  final Map<String, dynamic> department;
  final VoidCallback onTap;
  final String? path;
  final bool detailStyle;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Material(
      color: AppColors.canvas,
      child: InkWell(
        key: ValueKey(
          'enterprise-department-${departmentId(department['id'])}',
        ),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: detailStyle ? 76 : 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: detailStyle
                        ? AppColors.departmentSky
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.apartment_rounded,
                    size: 22,
                    color: AppColors.interactive,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        departmentText(department['name']),
                        maxLines: large ? null : 1,
                        overflow: large ? null : TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: AppColors.brandDeep,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (detailStyle) ...[
                            const Icon(
                              Icons.person_outline_rounded,
                              size: 15,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              '负责人：${departmentText(department['leader'], '待指定')}',
                              maxLines: large ? null : 1,
                              overflow: large ? null : TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                height: 1.3,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (large)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: _count(),
                        ),
                      if (path != null && path!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            path!,
                            maxLines: large ? null : 1,
                            overflow: large ? null : TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!large) ...[const SizedBox(width: 8), _count()],
                const SizedBox(width: 7),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: AppColors.homeMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _count() => Text(
    '${departmentId(department['members']) ?? 0}人',
    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
  );
}
