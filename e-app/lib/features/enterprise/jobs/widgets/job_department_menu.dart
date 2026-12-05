import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

typedef JobDepartmentSelection = ({String? department});

class JobDepartmentMenu extends StatefulWidget {
  const JobDepartmentMenu({
    super.key,
    required this.selected,
    required this.loadDepartments,
    required this.onSelected,
    this.maxHeight = 310,
  });
  final String? selected;
  final Future<List<String>> Function() loadDepartments;
  final ValueChanged<String?> onSelected;
  final double maxHeight;

  @override
  State<JobDepartmentMenu> createState() => _JobDepartmentMenuState();
}

class _JobDepartmentMenuState extends State<JobDepartmentMenu> {
  List<String> _departments = const [];
  bool _loading = true, _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final rows = await widget.loadDepartments();
      if (!mounted) return;
      setState(
        () => _departments =
            rows
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toSet()
                .toList()
              ..sort(),
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _option(String? value) {
    final active = widget.selected == value;
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        key: ValueKey(
          value == null ? 'jobs-department-all' : 'jobs-department-$value',
        ),
        onTap: () => widget.onSelected(value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          color: active ? AppColors.homeBlueSoft : null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value ?? '全部部门',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                    color: active ? AppColors.interactive : AppColors.homeInk,
                  ),
                ),
              ),
              if (active)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: AppColors.interactive,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: widget.maxHeight),
    child: SingleChildScrollView(
      key: const ValueKey('jobs-department-list'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              '所属部门',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.homeMuted,
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.homeBorder),
          _option(null),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '正在读取部门…',
                style: TextStyle(fontSize: 12, color: AppColors.homeMuted),
              ),
            ),
          if (_failed) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                '部门读取失败',
                style: TextStyle(fontSize: 12, color: AppColors.homeMuted),
              ),
            ),
            TextButton(
              key: const ValueKey('jobs-department-retry'),
              onPressed: _load,
              child: const Text('重试'),
            ),
          ],
          for (final department in {..._departments, ?widget.selected})
            _option(department),
        ],
      ),
    ),
  );
}
