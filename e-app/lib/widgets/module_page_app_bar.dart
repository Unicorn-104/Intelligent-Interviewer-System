import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Shared app bar for first-level modules opened from 「我的」.
///
/// Keeps every module title on the same 18sp brand-blue baseline and pulls it
/// close to a standard back arrow, instead of inheriting each page's old
/// title size, colour and leading gap.
class ModulePageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ModulePageAppBar({
    super.key,
    required this.title,
    this.actions,
    this.bottom,
    this.backKey,
    this.backgroundColor = Colors.transparent,
  });

  final String title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Key? backKey;
  final Color backgroundColor;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) => AppBar(
    backgroundColor: backgroundColor,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    foregroundColor: AppColors.brand,
    systemOverlayStyle: SystemUiOverlayStyle.dark,
    centerTitle: false,
    leadingWidth: 44,
    titleSpacing: 2,
    leading: Navigator.of(context).canPop()
        ? IconButton(
            key: backKey,
            onPressed: () => Navigator.of(context).maybePop(),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 44, height: 48),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back_rounded, size: 22),
          )
        : null,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppColors.brand,
      ),
    ),
    actions: actions,
    bottom: bottom,
  );
}
