import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class JobsHeader extends StatelessWidget {
  const JobsHeader({
    super.key,
    required this.search,
    required this.searchFocus,
    required this.onSearch,
    required this.onDismissSearch,
    required this.onPublish,
    required this.status,
    required this.onStatus,
  });

  final TextEditingController search;
  final FocusNode searchFocus;
  final VoidCallback onSearch, onDismissSearch, onPublish;
  final int? status;
  final ValueChanged<int?> onStatus;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        right: 22,
        top: 0,
        width: 130,
        height: 80,
        child: IgnorePointer(
          child: ExcludeSemantics(child: CustomPaint(painter: _CityPainter())),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '岗位',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact =
                    constraints.maxWidth < 360 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3;
                return Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('jobs-search'),
                        controller: search,
                        focusNode: searchFocus,
                        onTapOutside: (_) => onDismissSearch(),
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => onSearch(),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.homeInk,
                        ),
                        decoration: InputDecoration(
                          hintText: '搜索岗位或部门',
                          hintStyle: const TextStyle(
                            fontSize: 13,
                            color: AppColors.homeMuted,
                          ),
                          filled: true,
                          fillColor: AppColors.canvas.withValues(alpha: .92),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                          prefixIcon: IconButton(
                            tooltip: '搜索',
                            onPressed: onSearch,
                            icon: const Icon(
                              Icons.search_rounded,
                              size: 22,
                              color: AppColors.homeMuted,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: AppColors.homeSky,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: AppColors.interactive,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const ValueKey('jobs-publish'),
                      onPressed: onPublish,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        backgroundColor: AppColors.interactive,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!compact) ...[
                            const Icon(Icons.add_rounded, size: 19),
                            const SizedBox(width: 4),
                          ],
                          const Text(
                            '发布岗位',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (label, value) in <(String, int?)>[
                    ('全部', null),
                    ('在招', 1),
                    ('已下线', 0),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: ValueKey('jobs-filter-$value'),
                        label: Text(label),
                        selected: status == value,
                        showCheckmark: false,
                        onSelected: (_) => onStatus(value),
                        selectedColor: AppColors.interactive,
                        backgroundColor: AppColors.canvas.withValues(alpha: .8),
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 17,
                          vertical: 6,
                        ),
                        labelStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: status == value
                              ? AppColors.canvas
                              : AppColors.homeInk,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _CityPainter extends CustomPainter {
  const _CityPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 130, size.height / 80);
    for (final (left, top, width, height) in [
      (8.0, 35.0, 29.0, 45.0),
      (40.0, 23.0, 33.0, 57.0),
      (78.0, 5.0, 34.0, 75.0),
    ]) {
      final rect = Rect.fromLTWH(left, top, width, height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.homeBlue.withValues(alpha: .26),
              AppColors.homeBlue.withValues(alpha: .02),
            ],
          ).createShader(rect),
      );
      for (var y = top + 9; y < 67; y += 12) {
        for (var x = left + 6; x < left + width - 5; x += 11) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, 4, 6),
              const Radius.circular(1),
            ),
            Paint()..color = AppColors.canvas.withValues(alpha: .6),
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CityPainter oldDelegate) => false;
}
