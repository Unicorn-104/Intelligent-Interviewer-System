import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import 'profile_avatar_view.dart';
import 'profile_home_visuals.dart';

class ProfileIdentityCard extends StatelessWidget {
  const ProfileIdentityCard({
    super.key,
    required this.name,
    required this.avatar,
    required this.revision,
    required this.onEdit,
  });
  final String name;
  final String? avatar;
  final int revision;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: AppColors.homeBlueDeep.withValues(alpha: .055),
          blurRadius: 18,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Material(
      key: const Key('profile-card-frame'),
      color: AppColors.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: const ProfileIdentityWave(),
        child: InkWell(
          key: const Key('profile-business-card'),
          onTap: onEdit,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 330;
              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 14 : 18,
                  vertical: 18,
                ),
                child: Row(
                  children: [
                    ProfileAvatarView(
                      size: compact ? 64 : 72,
                      name: name,
                      url: avatar,
                      revision: revision,
                    ),
                    SizedBox(width: compact ? 12 : 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            key: const Key('profile-display-name'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.brandDeep,
                              fontSize: 24,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '个人资料',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(
                                Icons.edit_outlined,
                                size: 15,
                                color: AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('profile-edit'),
                      tooltip: '编辑资料',
                      onPressed: onEdit,
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.brand,
                        size: 26,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
