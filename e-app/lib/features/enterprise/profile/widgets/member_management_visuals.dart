import 'package:flutter/material.dart';

import '../../../../config/app_config.dart';
import '../../../../core/network/resource_url.dart';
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

/// 通讯录式招聘者卡片：头像、昵称、角色、部门与职务，整卡可进入聊天。
class MemberListCard extends StatelessWidget {
  const MemberListCard({
    super.key,
    required this.member,
    required this.isSelf,
    this.onChat,
  });
  final Map<String, dynamic> member;
  final bool isSelf;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    final id = memberId(member['userId']);
    final name = memberDisplayName(member);
    final role =
        member['roleName']?.toString() ??
        memberRoles[memberId(member['roleId'])];
    final job = memberText(member['jobTitle'], '');
    final meta = [
      memberDepartment(member),
      if (job.isNotEmpty) job,
    ].join(' · ');
    final avatar = resolveResourceUrl(
      memberText(member['avatar'], ''),
      apiBaseUrl: AppConfig.apiBaseUrl,
    );
    return Container(
      key: ValueKey('enterprise-member-$id'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: Semantics(
          button: onChat != null,
          label: onChat == null ? null : '与$name发消息',
          child: InkWell(
            key: onChat == null ? null : ValueKey('enterprise-member-chat-$id'),
            onTap: onChat,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
              child: Row(
                children: [
                  _MemberAvatar(
                    key: ValueKey('enterprise-member-avatar-$id'),
                    name: name,
                    url: avatar,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 5,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                                color: AppColors.brandDeep,
                              ),
                            ),
                            if (role != null)
                              _badge(
                                role,
                                background: AppColors.primarySoft,
                                foreground: AppColors.interactive,
                              ),
                            if (isSelf)
                              _badge(
                                '我',
                                background: AppColors.memberBackground,
                                foreground: AppColors.textMuted,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(
    String text, {
    required Color background,
    required Color foreground,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 10, height: 1.2, color: foreground),
    ),
  );
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({super.key, required this.name, required this.url});
  final String name;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        name.isEmpty ? '企' : name.characters.first,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.interactive,
        ),
      ),
    );
    return SizedBox(
      width: 46,
      height: 46,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: AppColors.interactiveSoft,
          child: url == null
              ? fallback
              : Image.network(
                  url!,
                  fit: BoxFit.cover,
                  headers: const {'Referer': 'http://localhost/'},
                  frameBuilder: (context, image, frame, synchronouslyLoaded) =>
                      synchronouslyLoaded || frame != null ? image : fallback,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

class MemberSectionHeader extends StatelessWidget {
  const MemberSectionHeader({super.key, required this.letter});
  final String letter;
  @override
  Widget build(BuildContext context) => Container(
    height: 24,
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      letter,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.homeMuted,
      ),
    ),
  );
}

class MemberAlphabetRail extends StatelessWidget {
  const MemberAlphabetRail({
    super.key,
    required this.available,
    required this.onSelected,
  });
  final Set<String> available;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final itemHeight = (constraints.maxHeight / memberIndexLetters.length)
          .clamp(8.0, 12.0);
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final letter in memberIndexLetters)
            GestureDetector(
              key: ValueKey('member-index-$letter'),
              behavior: HitTestBehavior.opaque,
              onTap: available.contains(letter)
                  ? () => onSelected(letter)
                  : null,
              child: SizedBox(
                width: 22,
                height: itemHeight,
                child: Center(
                  child: Text(
                    letter,
                    style: TextStyle(
                      color: available.contains(letter)
                          ? AppColors.interactive
                          : AppColors.hairline,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class MemberEmptyState extends StatelessWidget {
  const MemberEmptyState({super.key, required this.hasRecruiters});
  final bool hasRecruiters;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: const BoxDecoration(
            color: AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            hasRecruiters
                ? Icons.person_search_outlined
                : Icons.groups_outlined,
            size: 42,
            color: AppColors.interactive,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          hasRecruiters ? '未找到招聘者' : '暂无招聘者',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          hasRecruiters ? '试试其他关键词，或调整筛选条件' : '企业暂未配置招聘账号，请联系管理员在管理端添加',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}
