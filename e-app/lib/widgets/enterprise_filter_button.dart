import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 企业端统一筛选入口：浅色圆角方块 + 蓝色圆点表示已有筛选条件。
class EnterpriseFilterButton extends StatelessWidget {
  const EnterpriseFilterButton({
    super.key,
    required this.active,
    required this.onPressed,
    this.buttonKey,
    this.badgeKey,
    this.tooltip = '筛选',
  });

  final bool active;
  final VoidCallback onPressed;
  final Key? buttonKey;
  final Key? badgeKey;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    key: buttonKey,
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppColors.canvas,
      minimumSize: const Size.square(46),
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
    icon: Badge(
      key: badgeKey,
      isLabelVisible: active,
      smallSize: 6,
      backgroundColor: AppColors.interactive,
      child: const Icon(Icons.tune_rounded, size: 21, color: AppColors.brand),
    ),
  );
}
