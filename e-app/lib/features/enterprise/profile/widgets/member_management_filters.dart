import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../theme/app_theme.dart';
import '../data/member_management_data_source.dart';

class MemberFilterSheet extends StatefulWidget {
  const MemberFilterSheet({
    super.key,
    required this.filters,
    required this.departments,
    this.roles = memberRoles,
  });
  final MemberFilters filters;
  final List<String> departments;
  final Map<int, String> roles;
  @override
  State<MemberFilterSheet> createState() => _MemberFilterSheetState();
}

class _MemberFilterSheetState extends State<MemberFilterSheet> {
  late MemberFilters _draft = widget.filters;
  int _category = 0;
  final _scroll = ScrollController();
  final _sectionKeys = List.generate(3, (_) => GlobalKey());
  bool _jumping = false;

  List<String> get _sections => const ['角色', '所属部门', '账号状态'];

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

  void _clear() => setState(() => _draft = allMemberFilters);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .9,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(
                key: const Key('member-filter-close'),
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
              const Expanded(
                child: Text(
                  '筛选成员',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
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
                    key: const Key('member-filter-sidebar'),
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
                              key: ValueKey('member-filter-category-$index'),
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
                                child: Text(title, textAlign: TextAlign.center),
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
                  key: const Key('member-filter-scroll'),
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _section(0, [
                        _optionGrid([
                          _option(
                            '全部角色',
                            _draft.roleId == null,
                            () => _setRole(null),
                            const ValueKey('member-role-filter-null'),
                          ),
                          for (final role in widget.roles.entries)
                            _option(
                              role.value,
                              _draft.roleId == role.key,
                              () => _setRole(role.key),
                              ValueKey('member-role-filter-${role.key}'),
                            ),
                        ]),
                      ]),
                      _section(1, [
                        _optionGrid([
                          _option(
                            '全部部门',
                            _draft.department == null,
                            () => _setDepartment(null),
                            const ValueKey('member-department-filter-null'),
                          ),
                          for (final department in widget.departments)
                            _option(
                              department,
                              _draft.department == department,
                              () => _setDepartment(department),
                              ValueKey('member-department-filter-$department'),
                            ),
                        ]),
                      ]),
                      _section(2, [
                        _optionGrid([
                          for (final option in <(bool?, String)>[
                            (null, '全部状态'),
                            (true, '启用'),
                            (false, '停用'),
                          ])
                            _option(
                              option.$2,
                              _draft.enabled == option.$1,
                              () => _setStatus(option.$1),
                              ValueKey('member-status-filter-${option.$1}'),
                            ),
                        ]),
                      ]),
                      const Text(
                        '筛选仅作用于当前已加载的成员，不会改变成员数据。',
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
                  key: const Key('member-filter-clear'),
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
                  key: const Key('member-filter-apply'),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () =>
                      Navigator.pop<MemberFilters>(context, _draft),
                  child: const Text('确定'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  void _setRole(int? roleId) => setState(
    () => _draft = (
      roleId: roleId,
      department: _draft.department,
      enabled: _draft.enabled,
    ),
  );

  void _setDepartment(String? department) => setState(
    () => _draft = (
      roleId: _draft.roleId,
      department: department,
      enabled: _draft.enabled,
    ),
  );

  void _setStatus(bool? enabled) => setState(
    () => _draft = (
      roleId: _draft.roleId,
      department: _draft.department,
      enabled: enabled,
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
