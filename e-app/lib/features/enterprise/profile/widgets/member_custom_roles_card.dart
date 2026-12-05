import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../data/member_role_models.dart';

class MemberCustomRolesCard extends StatelessWidget {
  const MemberCustomRolesCard({
    super.key,
    required this.roles,
    required this.selected,
    required this.originalRoleId,
    required this.editable,
    required this.nameController,
    required this.nameError,
    required this.onAdd,
    required this.onRemove,
    required this.onSelected,
    required this.decoration,
  });
  final List<MemberRole> roles;
  final int? selected, originalRoleId;
  final bool editable;
  final TextEditingController nameController;
  final String? nameError;
  final VoidCallback onAdd;
  final ValueChanged<MemberRole> onRemove;
  final ValueChanged<int> onSelected;
  final BoxDecoration decoration;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: decoration,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '自定义角色',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '自定义角色沿用面试官权限，点击右上角完成后生效。',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('member-role-name'),
          controller: nameController,
          enabled: editable,
          maxLength: 40,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          onSubmitted: (_) => onAdd(),
          decoration: InputDecoration(
            hintText: '输入角色名称',
            errorText: nameError,
            filled: true,
            fillColor: AppColors.memberBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        OutlinedButton.icon(
          key: const Key('member-role-add'),
          onPressed: editable ? onAdd : null,
          icon: const Icon(Icons.add_rounded, size: 19),
          label: const Text('添加角色'),
        ),
        const SizedBox(height: 12),
        if (roles.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              '暂无自定义角色',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
        for (final role in roles)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: selected == role.id
                  ? AppColors.profileCardWave
                  : AppColors.memberBackground,
              borderRadius: BorderRadius.circular(14),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: ValueKey('member-role-option-${role.id}'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: editable ? () => onSelected(role.id) : null,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 16, 4, 16),
                        child: Row(
                          children: [
                            Icon(
                              selected == role.id
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              size: 22,
                              color: selected == role.id
                                  ? AppColors.interactive
                                  : AppColors.homeSubtle,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                role.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: AppColors.brandDeep,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('member-role-delete-${role.id}'),
                    tooltip:
                        role.memberCount > (originalRoleId == role.id ? 1 : 0)
                        ? '其他成员使用中，无法删除'
                        : '删除角色',
                    onPressed:
                        editable &&
                            role.memberCount <=
                                (originalRoleId == role.id ? 1 : 0)
                        ? () => onRemove(role)
                        : null,
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
            ),
          ),
        if (selected == null)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              '请选择一个角色后完成',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
      ],
    ),
  );
}
