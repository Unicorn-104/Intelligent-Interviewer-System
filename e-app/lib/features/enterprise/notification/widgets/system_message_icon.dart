import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

/// 消息列表与通知详情共享同一绿色系统铃铛。
class SystemMessageIcon extends StatelessWidget {
  const SystemMessageIcon({super.key, this.size = 48, this.softSquare = false});
  final double size;
  final bool softSquare;
  static const accent = Color(0xFF179E89);

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFFE1F7F2),
      shape: softSquare ? BoxShape.rectangle : BoxShape.circle,
      borderRadius: softSquare ? BorderRadius.circular(size * .38) : null,
      gradient: softSquare
          ? const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.canvas, AppColors.messagesSystemSoft],
            )
          : null,
    ),
    child: Icon(
      Icons.notifications_active_outlined,
      color: softSquare ? AppColors.messagesSystem : accent,
      size: size * .54,
    ),
  );
}
