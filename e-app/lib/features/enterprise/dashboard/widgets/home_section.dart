import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class HomeSection extends StatelessWidget {
  const HomeSection({
    super.key,
    required this.title,
    required this.child,
    this.onMore,
    this.subtitle,
    this.wrapInCard = true,
    this.moreLabel = '更多',
    this.cardPadding = const EdgeInsets.all(10),
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final VoidCallback? onMore;
  final bool wrapInCard;
  final String moreLabel;
  final EdgeInsetsGeometry cardPadding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final inlineSubtitle =
          constraints.maxWidth > 340 &&
          MediaQuery.textScalerOf(context).scale(1) < 1.4;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 3,
                      height: 18,
                      margin: const EdgeInsets.only(right: 9),
                      decoration: BoxDecoration(
                        color: AppColors.homePrimary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.homeInk,
                        ),
                      ),
                    ),
                    if (subtitle != null && inlineSubtitle) ...[
                      const SizedBox(width: 9),
                      Container(
                        width: 1,
                        height: 12,
                        color: AppColors.homeBorder,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.homeMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                if (onMore != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 24),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      backgroundColor: moreLabel.length > 2
                          ? AppColors.homeBlueSoft
                          : null,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onMore,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          moreLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: moreLabel.length > 2
                                ? AppColors.homePrimary
                                : AppColors.homeMuted,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 17,
                          color: moreLabel.length > 2
                              ? AppColors.homePrimary
                              : AppColors.homeMuted,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (subtitle != null && !inlineSubtitle) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(color: AppColors.homeMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 4),
          if (wrapInCard)
            Card(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AppColors.homeBorder),
              ),
              child: Padding(padding: cardPadding, child: child),
            )
          else
            child,
        ],
      );
    },
  );
}

/// A visible placeholder with one accessible description for the whole block.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key, this.rows = 3});
  final int rows;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '正在加载…',
    child: ExcludeSemantics(
      child: Column(
        children: [
          for (var index = 0; index < rows; index++) ...[
            if (index > 0) const SizedBox(height: 16),
            Row(
              children: [
                const CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.hairline,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(widthFactor: .65, child: _line(14)),
                      const SizedBox(height: 8),
                      FractionallySizedBox(widthFactor: .9, child: _line(10)),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('正在加载…', style: TextStyle(color: AppColors.muted)),
          ),
        ],
      ),
    ),
  );

  static Widget _line(double height) => Container(
    height: height,
    decoration: BoxDecoration(
      color: AppColors.hairline,
      borderRadius: BorderRadius.circular(4),
    ),
  );
}
