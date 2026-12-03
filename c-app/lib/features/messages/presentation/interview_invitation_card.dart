import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../domain/interview_invitation.dart';

class InterviewInvitationCard extends StatelessWidget {
  const InterviewInvitationCard({
    super.key,
    required this.invitation,
    required this.onTap,
  });
  final InterviewInvitation invitation;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InvitationMessageCard(
    heading: '面试邀请',
    icon: Icons.video_camera_front_outlined,
    title: invitation.title,
    description: invitation.description,
    actionLabel: '进入面试',
    onTap: onTap,
  );
}

/// 面试和笔试邀请共用的信息层级与操作区域。
class InvitationMessageCard extends StatelessWidget {
  const InvitationMessageCard({
    super.key,
    required this.heading,
    required this.icon,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onTap,
    this.descriptionMaxLines = 4,
  });

  final String heading, title, description, actionLabel;
  final IconData icon;
  final VoidCallback onTap;
  final int? descriptionMaxLines;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '查看$heading',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: AppColors.interactive, size: 23),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    heading,
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.brand,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              maxLines: descriptionMaxLines,
              overflow: descriptionMaxLines == null
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.bodySoft,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    actionLabel,
                    style: const TextStyle(
                      color: AppColors.interactive,
                      fontSize: 13,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: AppColors.interactive,
                  size: 20,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
