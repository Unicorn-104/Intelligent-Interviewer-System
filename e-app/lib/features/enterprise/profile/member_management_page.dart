import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import '../notification/conversation_page.dart';
import 'data/member_management_data_source.dart';
import 'widgets/member_management_filters.dart';
import 'widgets/member_management_sheets.dart';
import 'widgets/member_management_visuals.dart';

/// 企业招聘团队通讯录。
///
/// E-App 面向招聘者，仅展示当前企业已启用的招聘成员并发起沟通；
/// 成员的添加、启停和角色配置统一由管理端完成。
class MemberManagementPage extends StatefulWidget {
  const MemberManagementPage({
    super.key,
    this.source = const MemberManagementDataSource(),
    this.chatPageBuilder,
  });
  final MemberManagementDataSource source;

  /// 企业成员聊天页（可注入以隔离网络，测试用）；默认构建真实 ChatPage。
  final Widget Function(Map<String, dynamic> session)? chatPageBuilder;
  @override
  State<MemberManagementPage> createState() => _MemberManagementPageState();
}

class _MemberManagementPageState extends State<MemberManagementPage> {
  late final _controller = MemberManagementController(widget.source);
  final _search = TextEditingController();
  final _sectionKeys = <String, GlobalKey>{};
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

  GlobalKey _sectionKey(String letter) =>
      _sectionKeys.putIfAbsent(letter, () => GlobalKey());

  Future<void> _jumpTo(String letter) async {
    final sectionContext = _sectionKeys[letter]?.currentContext;
    if (sectionContext == null) return;
    await Scrollable.ensureVisible(
      sectionContext,
      alignment: 0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _chat(Map<String, dynamic> member) async {
    final id = memberId(member['userId']);
    final me = _controller.currentUserId;
    if (id == null || me == null || id == me || !memberEnabled(member)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final session = <String, dynamic>{
      'peerId': id,
      'peerName': memberText(
        member['nickName'],
        memberText(member['userName'], '企业成员'),
      ),
      'peerAvatar': memberText(member['avatar'], ''),
      'fromMemberManagement': true,
    };
    final builder = widget.chatPageBuilder ?? _defaultChatPage;
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: (_) => builder(session)));
  }

  Widget _memberCard(Map<String, dynamic> member) {
    final id = memberId(member['userId']);
    final isSelf = id != null && id == _controller.currentUserId;
    return MemberListCard(
      member: member,
      isSelf: isSelf,
      onChat: id == null || isSelf || _controller.currentUserId == null
          ? null
          : () => _chat(member),
    );
  }

  static Widget _defaultChatPage(Map<String, dynamic> session) =>
      ChatPage(session: session);

  Future<void> _filter(List<String> departments, Map<int, String> roles) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final filters = await showMemberSheet<MemberFilters>(
      context,
      MemberFilterSheet(
        filters: _filters,
        departments: departments,
        roles: roles,
      ),
    );
    if (mounted && filters != null) setState(() => _filters = filters);
  }

  Widget _section(MemberSection section) => Column(
    key: _sectionKey(section.letter),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MemberSectionHeader(
        key: ValueKey('member-section-${section.letter}'),
        letter: section.letter,
      ),
      const SizedBox(height: 4),
      for (var index = 0; index < section.members.length; index++) ...[
        if (index > 0) const SizedBox(height: 4),
        _memberCard(section.members[index]),
      ],
      const SizedBox(height: 6),
    ],
  );

  Widget _searchHeader({
    required List<String> departments,
    required Map<int, String> roles,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('member-search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索招聘者姓名 / 账号',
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
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              key: const Key('member-filter'),
              tooltip: '筛选招聘者',
              onPressed: () => _filter(departments, roles),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.memberSearch,
                minimumSize: const Size(46, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              icon: Badge(
                isLabelVisible: _filters != allMemberFilters,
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
        if (_controller.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '刷新失败：${_controller.error}',
                  style: const TextStyle(fontSize: 12, color: AppColors.error),
                ),
                TextButton(
                  onPressed: _controller.refresh,
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final recruiters = _controller.members.where(memberEnabled).toList();
      final rows = filterMembers(recruiters, _search.text, _filters);
      final sections = groupMembersByInitial(rows);
      final departments = recruiters.map(memberDepartment).toSet().toList()
        ..sort();
      final roles = <int, String>{
        ...memberRoles,
        for (final member in recruiters)
          if (memberId(member['roleId']) != null && member['roleName'] != null)
            memberId(member['roleId'])!: '${member['roleName']}',
      };
      final resultSummary = Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Text(
          rows.length == recruiters.length
              ? '共 ${recruiters.length} 位招聘者'
              : '当前 ${rows.length} 位 · 共 ${recruiters.length} 位',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.homeMuted),
        ),
      );
      final bottomSpacer = SizedBox(
        height: 28 + MediaQuery.paddingOf(context).bottom,
      );
      return MemberManagementBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: const ModulePageAppBar(title: '招聘团队'),
          body: !_controller.loaded
              ? _controller.error == null
                    ? const SkeletonList(rows: 5)
                    : PageMessage(
                        icon: Icons.people_outline_rounded,
                        title: '招聘团队加载失败',
                        message: _controller.error!,
                        onAction: _controller.refresh,
                      )
              : Column(
                  children: [
                    _searchHeader(departments: departments, roles: roles),
                    Expanded(
                      child: Stack(
                        children: [
                          RefreshIndicator(
                            onRefresh: _controller.refresh,
                            child: CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                if (rows.isEmpty)
                                  SliverFillRemaining(
                                    hasScrollBody: false,
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: Center(
                                            child: MemberEmptyState(
                                              hasRecruiters:
                                                  recruiters.isNotEmpty,
                                            ),
                                          ),
                                        ),
                                        resultSummary,
                                        bottomSpacer,
                                      ],
                                    ),
                                  )
                                else ...[
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      2,
                                      34,
                                      0,
                                    ),
                                    sliver: SliverToBoxAdapter(
                                      child: Column(
                                        children: [
                                          for (final section in sections)
                                            _section(section),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SliverToBoxAdapter(child: resultSummary),
                                  SliverToBoxAdapter(child: bottomSpacer),
                                ],
                              ],
                            ),
                          ),
                          if (rows.isNotEmpty)
                            Positioned(
                              right: 2,
                              top: 8,
                              bottom: 8,
                              child: MemberAlphabetRail(
                                available: {
                                  for (final section in sections)
                                    section.letter,
                                },
                                onSelected: _jumpTo,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      );
    },
  );
}
