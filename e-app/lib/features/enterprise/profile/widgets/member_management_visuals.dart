import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../data/member_management_data_source.dart';

class MemberManagementBackground extends StatelessWidget {
  const MemberManagementBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.canvas,
          AppColors.memberBackground,
          AppColors.profileBackground,
        ],
        stops: [0, .6, 1],
      ),
    ),
    child: SizedBox.expand(child: child),
  );
}

class MemberOverview extends StatelessWidget {
  const MemberOverview({super.key, required this.members});
  final List<Map<String, dynamic>> members;
  @override
  Widget build(BuildContext context) {
    final enabled = members.where(memberEnabled).length;
    final large = MediaQuery.textScalerOf(context).scale(12) > 17;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, item) in [
            (
              members.length,
              '成员总数',
              Icons.people_outline_rounded,
              AppColors.interactive,
            ),
            (enabled, '启用成员', Icons.how_to_reg_outlined, AppColors.interactive),
            (
              members.length - enabled,
              '停用成员',
              Icons.person_off_outlined,
              AppColors.memberPurple,
            ),
          ].indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: AppColors.memberBorder),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.brand.withValues(alpha: .055),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: CustomPaint(
                    painter: _SummaryLight(item.$4),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (large) ...[
                            Icon(item.$3, size: 25, color: item.$4),
                            const SizedBox(height: 7),
                            _number(item.$1),
                          ] else
                            Row(
                              children: [
                                Icon(item.$3, size: 25, color: item.$4),
                                const SizedBox(width: 7),
                                Expanded(child: _number(item.$1)),
                              ],
                            ),
                          const SizedBox(height: 7),
                          Text(
                            item.$2,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _number(int value) => Text(
    '$value',
    style: const TextStyle(
      fontSize: 24,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: AppColors.brandDeep,
    ),
  );
}

class _SummaryLight extends CustomPainter {
  const _SummaryLight(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width * .93, size.height * .75),
      size.height * .42,
      Paint()..color = color.withValues(alpha: .025),
    );
    canvas.drawCircle(
      Offset(size.width * .91, size.height * .91),
      size.height * .23,
      Paint()..color = color.withValues(alpha: .04),
    );
  }

  @override
  bool shouldRepaint(covariant _SummaryLight oldDelegate) =>
      oldDelegate.color != color;
}

class MemberListCard extends StatelessWidget {
  const MemberListCard({
    super.key,
    required this.member,
    required this.busy,
    required this.onRole,
    required this.onStatus,
  });
  final Map<String, dynamic> member;
  final bool busy;
  final VoidCallback? onRole;
  final ValueChanged<bool>? onStatus;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final id = memberId(member['userId']);
      final enabled = memberEnabled(member);
      final name = memberText(
        member['nickName'],
        memberText(member['userName'], '未命名成员'),
      );
      final role =
          member['roleName']?.toString() ??
          memberRoles[memberId(member['roleId'])];
      final compact =
          constraints.maxWidth < 330 ||
          MediaQuery.textScalerOf(context).scale(14) > 19;
      final job = memberText(member['jobTitle'], '');
      final identity = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.primarySoft,
            child: Text(
              name.characters.first,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                color: AppColors.interactive,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: AppColors.brandDeep,
                      ),
                    ),
                    if (role != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          role,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            color: AppColors.interactive,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 10,
                  runSpacing: 5,
                  children: [
                    _metadata(
                      Icons.apartment_outlined,
                      memberDepartment(member),
                    ),
                    if (job.isNotEmpty)
                      _metadata(Icons.work_outline_rounded, job),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '账号：${memberText(member['userName'], '未提供')}',
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      final controls = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            key: ValueKey('enterprise-member-status-$id'),
            value: enabled,
            onChanged: busy ? null : onStatus,
            activeThumbColor: AppColors.canvas,
            activeTrackColor: AppColors.interactive,
            inactiveThumbColor: AppColors.canvas,
            inactiveTrackColor: AppColors.messagesDivider,
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
          PopupMenuButton<int>(
            key: ValueKey('enterprise-member-more-$id'),
            tooltip: '成员操作',
            enabled: !busy && id != null,
            onSelected: (action) {
              FocusManager.instance.primaryFocus?.unfocus();
              if (action == 0) {
                onRole?.call();
              } else {
                onStatus?.call(!enabled);
              }
            },
            position: PopupMenuPosition.under,
            offset: const Offset(0, 5),
            color: AppColors.canvas,
            surfaceTintColor: Colors.transparent,
            elevation: 6,
            shadowColor: AppColors.brand.withValues(alpha: .12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            constraints: const BoxConstraints(minWidth: 160, maxWidth: 250),
            icon: const Icon(
              Icons.more_horiz_rounded,
              size: 22,
              color: AppColors.brand,
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 0,
                key: ValueKey('enterprise-member-role-$id'),
                child: const Row(
                  children: [
                    Icon(
                      Icons.manage_accounts_outlined,
                      size: 20,
                      color: AppColors.brand,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '角色管理',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.brandDeep,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 1,
                child: Row(
                  children: [
                    Icon(
                      enabled
                          ? Icons.person_off_outlined
                          : Icons.how_to_reg_outlined,
                      size: 20,
                      color: AppColors.brand,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        enabled ? '停用成员' : '启用成员',
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.brandDeep,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
      return Container(
        key: ValueKey('enterprise-member-$id'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.memberBorder),
          boxShadow: [
            BoxShadow(
              color: AppColors.brand.withValues(alpha: .02),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact) ...[
              identity,
              Row(
                children: [
                  const SizedBox(width: 56),
                  if (busy)
                    const Expanded(
                      child: Text(
                        '保存中…',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  controls,
                ],
              ),
            ] else
              Row(
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 4),
                  Column(
                    children: [
                      controls,
                      if (busy)
                        const Text(
                          '保存中…',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      );
    },
  );

  Widget _metadata(IconData icon, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 14, color: AppColors.textMuted),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            height: 1.35,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );
}

class MemberEmptyState extends StatelessWidget {
  const MemberEmptyState({
    super.key,
    required this.hasMembers,
    required this.onAction,
  });
  final bool hasMembers;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 42),
    child: Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: const BoxDecoration(
            color: AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            hasMembers
                ? Icons.person_search_outlined
                : Icons.group_add_outlined,
            size: 42,
            color: AppColors.interactive,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          hasMembers ? '未找到匹配成员' : '暂无企业成员',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          hasMembers ? '试试其他关键词，或调整筛选条件' : '添加团队成员，一起推进招聘工作',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
        const SizedBox(height: 18),
        TextButton.icon(
          onPressed: onAction,
          icon: Icon(
            hasMembers
                ? Icons.restart_alt_rounded
                : Icons.person_add_alt_1_outlined,
            size: 20,
          ),
          label: Text(hasMembers ? '重置查询' : '添加成员'),
        ),
      ],
    ),
  );
}
