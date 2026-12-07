import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_theme.dart';
import 'data/member_management_data_source.dart';
import 'widgets/member_management_visuals.dart';
import 'widgets/member_custom_roles_card.dart';

/// Role selection stays local until the user presses the navigation-bar action.
class MemberRolePage extends StatefulWidget {
  const MemberRolePage({
    super.key,
    required this.member,
    required this.onSave,
    this.source = const MemberManagementDataSource(),
  });
  final Map<String, dynamic> member;
  final Future<bool> Function(MemberRoleEdit) onSave;
  final MemberManagementDataSource source;
  @override
  State<MemberRolePage> createState() => _MemberRolePageState();
}

class _MemberRolePageState extends State<MemberRolePage> {
  late int? _selected = memberId(widget.member['roleId']);
  final _name = TextEditingController();
  MemberRoleCatalog? _catalog;
  List<MemberRole> _custom = [];
  final _deleted = <int>[];
  int _nextId = -1;
  bool _loading = true;
  bool _busy = false;
  String? _nameError;
  bool get _editable => !_busy && _catalog?.canManage == true;
  Map<int, String> get _options => {
    ...memberRoles,
    for (final r in _custom) r.id: r.name,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalog = await widget.source.loadRoles();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _custom = catalog.roles.where((r) => r.custom).toList();
      });
    } catch (error) {
      if (mounted) setState(() => _error = memberFailure(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _add() {
    if (!_editable) return;
    final name = _name.text.trim();
    String? error;
    if (name.isEmpty ||
        name.runes.length > 40 ||
        name.runes.any((c) => c < 32 || c >= 127 && c <= 159)) {
      error = '请输入1至40个字符的角色名称';
    } else if (_options.values.any(
      (n) => n.toLowerCase() == name.toLowerCase(),
    )) {
      error = '角色名称已存在';
    } else if (_custom.where((r) => r.id < 0).length >= 50) {
      error = '单次最多新增50个角色';
    }
    setState(() {
      _nameError = error;
      if (error == null) {
        final role = MemberRole(_nextId--, name, custom: true);
        _custom.add(role);
        _selected = role.id;
        _name.clear();
      }
    });
    if (error == null) FocusManager.instance.primaryFocus?.unfocus();
  }

  void _remove(MemberRole role) {
    setState(() {
      _custom.remove(role);
      if (role.id > 0) _deleted.add(role.id);
      if (_selected == role.id) _selected = null;
    });
  }

  String? _error;

  Future<void> _save() async {
    if (!_editable || !_options.containsKey(_selected)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_selected == memberId(widget.member['roleId']) &&
        _deleted.isEmpty &&
        !_custom.any((r) => r.id < 0)) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final changed = await widget.onSave(
        MemberRoleEdit(
          roleId: _selected!,
          createRoles: _custom.where((r) => r.id < 0).toList(),
          deleteRoleIds: List.of(_deleted),
        ),
      );
      if (mounted) {
        if (changed) {
          Navigator.pop(context, true);
        } else {
          setState(() => _busy = false);
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = memberFailure(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: MemberManagementBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text(
            '角色管理',
            style: TextStyle(
              fontSize: 21,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          titleSpacing: 4,
          toolbarHeight: 60,
          foregroundColor: AppColors.brandDeep,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            icon: const BackButtonIcon(),
          ),
          actions: [
            TextButton(
              key: const Key('member-role-save'),
              onPressed: !_editable || !_options.containsKey(_selected)
                  ? null
                  : _save,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.interactive,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      '完成',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            28 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _identity(),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: _cardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.layers_outlined,
                          size: 25,
                          color: AppColors.interactive,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '选择角色',
                              style: TextStyle(
                                fontSize: 18,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                                color: AppColors.brandDeep,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '为该成员指定一个角色',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.dangerSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (!_loading && _catalog == null)
                    TextButton(onPressed: _load, child: const Text('重新加载角色')),
                  if (_catalog != null && !_catalog!.canManage)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('仅企业管理员可管理角色'),
                    ),
                  const SizedBox(height: 18),
                  for (final role in memberRoles.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        checked: _selected == role.key,
                        inMutuallyExclusiveGroup: true,
                        child: Material(
                          color: _selected == role.key
                              ? AppColors.profileCardWave
                              : AppColors.memberBackground,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            key: ValueKey('member-role-option-${role.key}'),
                            borderRadius: BorderRadius.circular(14),
                            onTap: !_editable
                                ? null
                                : () => setState(() => _selected = role.key),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 17,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      role.value,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        height: 1.4,
                                        color: AppColors.brandDeep,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Icon(
                                    _selected == role.key
                                        ? Icons.check_circle_rounded
                                        : Icons.circle_outlined,
                                    size: 23,
                                    color: _selected == role.key
                                        ? AppColors.interactive
                                        : AppColors.homeSubtle,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MemberCustomRolesCard(
              roles: _custom,
              selected: _selected,
              originalRoleId: memberId(widget.member['roleId']),
              editable: _editable,
              nameController: _name,
              nameError: _nameError,
              onAdd: _add,
              onRemove: _remove,
              onSelected: (id) => setState(() => _selected = id),
              decoration: _cardDecoration(),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _identity() {
    final name = memberText(
      widget.member['nickName'],
      memberText(widget.member['userName'], '未命名成员'),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: AppColors.primarySoft,
            child: Text(
              name.characters.first,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w600,
                color: AppColors.interactive,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 19,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brandDeep,
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _metadata(
                      Icons.apartment_outlined,
                      memberDepartment(widget.member),
                    ),
                    _metadata(
                      Icons.badge_outlined,
                      '账号：${memberText(widget.member['userName'], '未提供')}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metadata(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 16, color: AppColors.textMuted),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            color: AppColors.textMuted,
          ),
        ),
      ),
    ],
  );

  BoxDecoration _cardDecoration() => BoxDecoration(
    color: AppColors.canvas.withValues(alpha: .93),
    borderRadius: BorderRadius.circular(21),
    border: Border.all(color: AppColors.memberBorder),
    boxShadow: [
      BoxShadow(
        color: AppColors.brand.withValues(alpha: .035),
        blurRadius: 16,
        offset: const Offset(0, 4),
      ),
    ],
  );
}
