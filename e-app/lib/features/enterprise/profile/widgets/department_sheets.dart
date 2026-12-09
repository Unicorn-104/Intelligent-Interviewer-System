import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../data/department_data_source.dart';
import 'department_tree.dart';

typedef DepartmentFilter = ({String field, int? status});

class DepartmentFilterSheet extends StatefulWidget {
  const DepartmentFilterSheet({super.key, required this.filter});
  final DepartmentFilter filter;
  @override
  State<DepartmentFilterSheet> createState() => _DepartmentFilterSheetState();
}

class _DepartmentFilterSheetState extends State<DepartmentFilterSheet> {
  late String _field = widget.filter.field;
  late int? _status = widget.filter.status;
  @override
  Widget build(BuildContext context) => _SheetContent(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, '筛选部门'),
        const SizedBox(height: 18),
        const Text(
          '搜索范围',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in [
              ('all', '部门名与负责人'),
              ('name', '部门名'),
              ('leader', '负责人'),
            ])
              ChoiceChip(
                key: ValueKey('department-field-${option.$1}'),
                label: Text(option.$2),
                selected: _field == option.$1,
                onSelected: (_) => setState(() => _field = option.$1),
              ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          '部门状态',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in <(int?, String)>[
              (null, '全部'),
              (1, '启用'),
              (0, '停用'),
            ])
              ChoiceChip(
                key: ValueKey('department-status-${option.$1}'),
                label: Text(option.$2),
                selected: _status == option.$1,
                onSelected: (_) => setState(() => _status = option.$1),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _field = 'all';
                  _status = null;
                }),
                child: const Text('重置'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const Key('department-filter-apply'),
                onPressed: () => Navigator.pop<DepartmentFilter>(context, (
                  field: _field,
                  status: _status,
                )),
                child: const Text('确定'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class DepartmentDeleteSheet extends StatefulWidget {
  const DepartmentDeleteSheet({
    super.key,
    required this.department,
    required this.hasChildren,
    required this.onDelete,
  });
  final Map<String, dynamic> department;
  final bool hasChildren;
  final Future<void> Function() onDelete;
  @override
  State<DepartmentDeleteSheet> createState() => _DepartmentDeleteSheetState();
}

class _DepartmentDeleteSheetState extends State<DepartmentDeleteSheet> {
  bool _busy = false;
  String? _error;
  Future<void> _delete() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDelete();
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = departmentFailure(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = departmentId(widget.department['members']) ?? 0;
    final blocked = members > 0 || widget.hasChildren;
    return PopScope(
      canPop: !_busy,
      child: _SheetContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, '删除部门', busy: _busy),
            const SizedBox(height: 14),
            Text(
              departmentText(widget.department['name']),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.brandDeep,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                '成员不会自动转移，也不会被删除。请先调整成员的部门归属，并处理子部门，确认本部门为空后再删除。',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              blocked
                  ? '当前仍有${members > 0 ? '$members 位成员' : ''}${members > 0 && widget.hasChildren ? '和' : ''}${widget.hasChildren ? '下级部门' : ''}，暂不可删除。'
                  : '确认删除该部门？删除后无法恢复。',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textMuted,
                height: 1.5,
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  key: const Key('department-delete-error'),
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.pop(context, false),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('department-confirm-delete'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                    ),
                    onPressed: blocked || _busy ? null : _delete,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.canvas,
                            ),
                          )
                        : Text(blocked ? '暂不可删除' : '确认删除'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Widget _header(BuildContext context, String title, {bool busy = false}) => Row(
  children: [
    Expanded(
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: AppColors.brandDeep,
        ),
      ),
    ),
    IconButton(
      tooltip: '关闭',
      onPressed: busy ? null : () => Navigator.pop(context),
      icon: const Icon(Icons.close_rounded),
    ),
  ],
);

class _SheetContent extends StatelessWidget {
  const _SheetContent({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .88,
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: child,
    ),
  );
}
