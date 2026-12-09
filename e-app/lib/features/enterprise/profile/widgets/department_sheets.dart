import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../theme/app_theme.dart';
import '../data/department_data_source.dart';
import 'department_tree.dart';

typedef DepartmentFilter = ({String field, int? status});

/// 部门筛选页：与招聘团队筛选保持一致的全屏左右分栏布局，不再使用底部弹窗。
class DepartmentFilterPage extends StatefulWidget {
  const DepartmentFilterPage({super.key, required this.filter});
  final DepartmentFilter filter;
  @override
  State<DepartmentFilterPage> createState() => _DepartmentFilterPageState();
}

class _DepartmentFilterPageState extends State<DepartmentFilterPage> {
  late String _field = widget.filter.field;
  late int? _status = widget.filter.status;
  int _category = 0;
  final _scroll = ScrollController();
  final _sectionKeys = List.generate(2, (_) => GlobalKey());
  bool _jumping = false;

  static const _sections = ['搜索范围', '部门状态'];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncCategory);
  }

  @override
  void dispose() {
    _scroll.removeListener(_syncCategory);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _jumpToSection(int index) async {
    final target = _sectionKeys[index].currentContext;
    if (target == null || !_scroll.hasClients) return;
    FocusScope.of(context).unfocus();
    setState(() => _category = index);
    _jumping = true;
    try {
      await Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeInOut,
        alignment: 0,
      );
    } finally {
      _jumping = false;
    }
  }

  void _syncCategory() {
    if (!mounted || _jumping || !_scroll.hasClients) return;
    var current = 0;
    for (var index = 0; index < _sectionKeys.length; index++) {
      final render = _sectionKeys[index].currentContext?.findRenderObject();
      if (render == null || !render.attached) continue;
      final viewport = RenderAbstractViewport.maybeOf(render);
      if (viewport == null) continue;
      final offset = viewport.getOffsetToReveal(render, 0).offset;
      if (offset <= _scroll.offset + 20) current = index;
    }
    if (_scroll.position.maxScrollExtent > 0 &&
        _scroll.offset >= _scroll.position.maxScrollExtent - 1) {
      current = _sectionKeys.length - 1;
    }
    if (_category != current) setState(() => _category = current);
  }

  void _clear() => setState(() {
    _field = 'all';
    _status = null;
  });

  void _apply() => Navigator.pop<DepartmentFilter>(context, (
    field: _field,
    status: _status,
  ));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.canvas,
    body: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('department-filter-close'),
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const Expanded(
                    child: Text(
                      '筛选部门',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 88,
                    child: ColoredBox(
                      color: AppColors.background,
                      child: SingleChildScrollView(
                        key: const Key('department-filter-sidebar'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (index, title) in _sections.indexed)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _category == index
                                      ? AppColors.canvas
                                      : null,
                                  border: Border(
                                    left: BorderSide(
                                      width: 3,
                                      color: _category == index
                                          ? AppColors.interactive
                                          : Colors.transparent,
                                    ),
                                  ),
                                ),
                                child: TextButton(
                                  key: ValueKey(
                                    'department-filter-category-$index',
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 18,
                                    ),
                                    foregroundColor: _category == index
                                        ? AppColors.interactive
                                        : AppColors.textSecondary,
                                    shape: const RoundedRectangleBorder(),
                                  ),
                                  onPressed: () => _jumpToSection(index),
                                  child: Semantics(
                                    selected: _category == index,
                                    child: Text(
                                      title,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: const Key('department-filter-scroll'),
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _section(0, [
                            _optionGrid([
                              _option(
                                '部门名与负责人',
                                _field == 'all',
                                () => setState(() => _field = 'all'),
                                const ValueKey('department-field-all'),
                              ),
                              _option(
                                '部门名',
                                _field == 'name',
                                () => setState(() => _field = 'name'),
                                const ValueKey('department-field-name'),
                              ),
                              _option(
                                '负责人',
                                _field == 'leader',
                                () => setState(() => _field = 'leader'),
                                const ValueKey('department-field-leader'),
                              ),
                            ]),
                          ]),
                          _section(1, [
                            _optionGrid([
                              _option(
                                '全部',
                                _status == null,
                                () => setState(() => _status = null),
                                const ValueKey('department-status-null'),
                              ),
                              _option(
                                '启用',
                                _status == 1,
                                () => setState(() => _status = 1),
                                const ValueKey('department-status-1'),
                              ),
                              _option(
                                '停用',
                                _status == 0,
                                () => setState(() => _status = 0),
                                const ValueKey('department-status-0'),
                              ),
                            ]),
                          ]),
                          const Text(
                            '筛选仅作用于当前部门目录，不会修改部门数据。',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('department-filter-clear'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.background,
                        foregroundColor: AppColors.textSecondary,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _clear,
                      child: const Text('清除'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const Key('department-filter-apply'),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _apply,
                      child: const Text('确定'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _section(int index, List<Widget> children) => Padding(
    key: _sectionKeys[index],
    padding: const EdgeInsets.only(bottom: 30),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: _sections[index],
            children: const [
              TextSpan(
                text: '（单选）',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    ),
  );

  Widget _optionGrid(List<Widget> children) => LayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
      final columns =
          constraints.maxWidth < 180 ||
              (largeText && constraints.maxWidth < 300)
          ? 1
          : 2;
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 10,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );

  Widget _option(String title, bool selected, VoidCallback onTap, Key key) =>
      OutlinedButton(
        key: key,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          foregroundColor: selected
              ? AppColors.interactive
              : AppColors.textSecondary,
          backgroundColor: selected ? AppColors.canvas : AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          side: BorderSide(
            color: selected ? AppColors.interactive : Colors.transparent,
          ),
        ),
        child: Semantics(
          selected: selected,
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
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
