import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.nickname,
    required this.greeting,
    required this.unread,
    required this.onNotifications,
    required this.onFeatures,
  });

  final String nickname, greeting;
  final int unread;
  final VoidCallback onNotifications, onFeatures;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final compact = constraints.maxWidth < 360 || scaler.scale(1) > 1.3;
      final textTop = compact ? 62.0 : 28.0;
      final height = math.max(
        156.0,
        textTop + scaler.scale(26) * 1.3 * 2 + scaler.scale(13) * 1.5 * 2 + 24,
      );
      return SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                  Colors.transparent,
                      AppColors.canvas,
                      AppColors.canvas,
                      Colors.transparent,
                    ],
                    stops: [0, .12, .66, 1],
                  ).createShader(bounds),
                  child: Image.asset(
                    'assets/images/home-header-reference.png',
                    key: const ValueKey('home-header-background'),
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        AppColors.canvas.withValues(alpha: compact ? .80 : .36),
                        AppColors.canvas.withValues(alpha: compact ? .50 : 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              top: textTop,
              right: compact ? 20 : constraints.maxWidth * .37,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$greeting，$nickname',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 26,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.5,
                      color: AppColors.homeInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '今天也让招聘有序推进',
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 12,
              top: 10,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Badge(
                    key: const ValueKey('home-notice-badge'),
                    isLabelVisible: unread > 0,
                    label: Text(unread > 99 ? '99+' : '$unread'),
                    child: _action(
                      '通知与公告',
                      Icons.notifications_none_rounded,
                      onNotifications,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _action('更多功能', Icons.apps_rounded, onFeatures),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _action(String label, IconData icon, VoidCallback onTap) => IconButton(
    tooltip: label,
    onPressed: onTap,
    style: IconButton.styleFrom(
      foregroundColor: AppColors.homeBlueDeep,
      backgroundColor: AppColors.canvas.withValues(alpha: .72),
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 22),
  );
}

class HomeSearchBar extends StatefulWidget {
  const HomeSearchBar({super.key, required this.onSearch});
  final ValueChanged<String> onSearch;

  @override
  State<HomeSearchBar> createState() => _HomeSearchBarState();
}

class _HomeSearchBarState extends State<HomeSearchBar> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() => widget.onSearch(_query.text.trim());

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: AppColors.homePrimary.withValues(alpha: .55)),
      boxShadow: [
        BoxShadow(
          color: AppColors.homePrimary.withValues(alpha: .04),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 12, right: 8),
          child: Icon(
            Icons.search_rounded,
            size: 22,
            color: AppColors.textSecondary,
          ),
        ),
        Expanded(
          child: TextField(
            key: const ValueKey('home-search-input'),
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: const InputDecoration(
              hintText: '搜索岗位 / 面试 / 关键词',
              hintStyle: TextStyle(fontSize: 13, color: AppColors.homeMuted),
              isDense: true,
              filled: false,
              contentPadding: EdgeInsets.symmetric(vertical: 12),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
        FilledButton(
          onPressed: _search,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.homePrimary,
            minimumSize: const Size(64, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: const StadiumBorder(),
          ),
          child: const Text('搜索'),
        ),
      ],
    ),
  );
}
