import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import 'data/member_management_data_source.dart';
import 'member_role_page.dart';
import 'widgets/member_management_filters.dart';
import 'widgets/member_management_sheets.dart';
import 'widgets/member_management_visuals.dart';

class MemberManagementPage extends StatefulWidget {
  const MemberManagementPage({
    super.key,
    this.source = const MemberManagementDataSource(),
  });
  final MemberManagementDataSource source;
  @override
  State<MemberManagementPage> createState() => _MemberManagementPageState();
}

class _MemberManagementPageState extends State<MemberManagementPage> {
  late final _controller = MemberManagementController(widget.source);
  final _search = TextEditingController();
  MemberFilters _filters = allMemberFilters;
  @override
  void initState() {
    super.initState();
    _controller.refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _message(String message) {
    if (mounted) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1500),
        ),
      );
    }
  }

  Future<void> _invite() async {
    FocusManager.instance.primaryFocus?.unfocus();
    MemberRoleCatalog catalog;
    try {
      catalog = await widget.source.loadRoles();
    } catch (error) {
      _message(memberFailure(error));
      return;
    }
    if (!mounted) return;
    final result = await showMemberSheet<Map<String, dynamic>>(
      context,
      MemberInviteSheet(
        onInvite: _controller.invite,
        roles: {
          for (final role in catalog.roles)
            if (catalog.canManage || role.id != 101) role.id: role.name,
        },
      ),
    );
    if (result == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.canvas,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('添加成功'),
        content: SingleChildScrollView(
          child: SelectableText(
            '初始密码：${memberText(result['initPassword'], '后端未返回')}\n请通知成员登录后立即修改密码。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> _role(Map<String, dynamic> member) async {
    final id = memberId(member['userId']);
    if (id == null || _controller.busyIds.contains(id)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => MemberRolePage(
          member: member,
          source: widget.source,
          onSave: (edit) => _controller.saveRoles(id, edit),
        ),
      ),
    );
    if (changed == true) _message('成员角色已更新');
  }

  Future<void> _status(int id, bool enabled) async {
    if (_controller.busyIds.contains(id)) return;
    try {
      final changed = await _controller.changeStatus(id, enabled);
      if (changed) _message(enabled ? '成员已启用' : '成员已停用');
    } catch (error) {
      _message(memberFailure(error));
    }
  }

  Future<void> _filter(List<String> departments) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final filters = await showMemberSheet<MemberFilters>(
      context,
      MemberFilterSheet(
        filters: _filters,
        departments: departments,
        roles: _controller.roleNames,
      ),
    );
    if (mounted && filters != null) setState(() => _filters = filters);
  }

  void _reset() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _search.clear();
      _filters = allMemberFilters;
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final compactHeader =
          MediaQuery.sizeOf(context).width < 360 ||
          MediaQuery.textScalerOf(context).scale(14) > 20;
      final rows = filterMembers(_controller.members, _search.text, _filters);
      final departments =
          _controller.members.map(memberDepartment).toSet().toList()..sort();
      return MemberManagementBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: const Text(
              '成员管理',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
            ),
            foregroundColor: AppColors.brandDeep,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            systemOverlayStyle: SystemUiOverlayStyle.dark,
            scrolledUnderElevation: 0,
            actions: [
              if (compactHeader)
                IconButton(
                  key: const Key('enterprise-management-invite'),
                  tooltip: '添加成员',
                  onPressed: _invite,
                  icon: const Icon(
                    Icons.person_add_alt_1_outlined,
                    size: 24,
                    color: AppColors.interactive,
                  ),
                )
              else
                TextButton.icon(
                  key: const Key('enterprise-management-invite'),
                  onPressed: _invite,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 23),
                  label: const Text(
                    '添加成员',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: !_controller.loaded
              ? _controller.error == null
                    ? const SkeletonList(rows: 5)
                    : PageMessage(
                        icon: Icons.people_outline_rounded,
                        title: '成员加载失败',
                        message: _controller.error!,
                        onAction: _controller.refresh,
                      )
              : RefreshIndicator(
                  onRefresh: _controller.refresh,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              MemberOverview(members: _controller.members),
                              const SizedBox(height: 22),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: const Key('member-search'),
                                      controller: _search,
                                      onChanged: (_) => setState(() {}),
                                      onSubmitted: (_) => FocusManager
                                          .instance
                                          .primaryFocus
                                          ?.unfocus(),
                                      onTapOutside: (_) => FocusManager
                                          .instance
                                          .primaryFocus
                                          ?.unfocus(),
                                      textInputAction: TextInputAction.search,
                                      decoration: InputDecoration(
                                        hintText: '搜索成员姓名 / 账号',
                                        hintStyle: const TextStyle(
                                          fontSize: 13,
                                          color: AppColors.homeMuted,
                                        ),
                                        filled: true,
                                        fillColor: AppColors.memberSearch,
                                        prefixIcon: const Icon(
                                          Icons.search_rounded,
                                          size: 23,
                                          color: AppColors.brand,
                                        ),
                                        suffixIcon: _search.text.isEmpty
                                            ? null
                                            : IconButton(
                                                tooltip: '清空搜索',
                                                onPressed: () {
                                                  _search.clear();
                                                  setState(() {});
                                                },
                                                icon: const Icon(
                                                  Icons.close_rounded,
                                                  size: 18,
                                                ),
                                              ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 14,
                                            ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  IconButton(
                                    key: const Key('member-filter'),
                                    tooltip: '筛选成员',
                                    onPressed: () => _filter(departments),
                                    style: IconButton.styleFrom(
                                      backgroundColor: AppColors.memberSearch,
                                      minimumSize: const Size(46, 46),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                    ),
                                    icon: Badge(
                                      isLabelVisible:
                                          _filters != allMemberFilters,
                                      smallSize: 6,
                                      backgroundColor: AppColors.interactive,
                                      child: const Icon(
                                        Icons.filter_alt_outlined,
                                        size: 23,
                                        color: AppColors.brandDeep,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              if (_controller.error != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '刷新失败：${_controller.error}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.error,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: _controller.refresh,
                                        child: const Text('重试'),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),
                      ),
                      if (rows.isEmpty)
                        SliverToBoxAdapter(
                          child: MemberEmptyState(
                            hasMembers: _controller.members.isNotEmpty,
                            onAction: _controller.members.isEmpty
                                ? _invite
                                : _reset,
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverList.separated(
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final member = rows[index];
                              final id = memberId(member['userId']);
                              return MemberListCard(
                                member: member,
                                busy: _controller.busyIds.contains(id),
                                onRole: id == null ? null : () => _role(member),
                                onStatus: id == null
                                    ? null
                                    : (enabled) => _status(id, enabled),
                              );
                            },
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: Text(
                            rows.length == _controller.members.length
                                ? '共 ${_controller.members.length} 人'
                                : '当前 ${rows.length} 人 · 共 ${_controller.members.length} 人',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.homeMuted,
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 36 + MediaQuery.paddingOf(context).bottom,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      );
    },
  );
}
