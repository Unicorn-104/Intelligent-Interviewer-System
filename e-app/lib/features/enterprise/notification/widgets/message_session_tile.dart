import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/message_view_data.dart';
import 'message_avatar.dart';
import 'system_message_icon.dart';

class MessageSessionTile extends StatelessWidget {
  const MessageSessionTile({
    super.key,
    required this.name,
    required this.preview,
    required this.time,
    required this.unread,
    required this.onTap,
    this.system = false,
    this.avatar,
  });
  final String name, preview;
  final DateTime? time;
  final int unread;
  final VoidCallback? onTap;
  final bool system;
  final String? avatar;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: system
                ? const SystemMessageIcon(softSquare: true)
                : MessageAvatar(name: name, url: avatar),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (MediaQuery.textScalerOf(context).scale(1) > 1.4)
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontSize: 16,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.brand,
                            fontSize: 16,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        time == null && system ? '' : messageDate(time),
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                          height: 1.55,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    MessageUnreadBadge(count: unread),
                  ],
                ),
                if (MediaQuery.textScalerOf(context).scale(1) > 1.4 &&
                    time != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    messageDate(time),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
