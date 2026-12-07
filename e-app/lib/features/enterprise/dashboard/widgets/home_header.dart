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
      final compact = constraints.maxWidth < 300 || scaler.scale(1) > 1.3;
      return ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 96,
          minWidth: constraints.maxWidth,
        ),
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
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                compact ? 56 : 20,
                compact ? 16 : constraints.maxWidth * .35,
                18,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$greeting，$nickname',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.5,
                      color: AppColors.homeInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '今天也让招聘有序推进',
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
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
                  const SizedBox(width: 4),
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
      minimumSize: const Size(40, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(icon, size: 20),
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

  void _search() {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onSearch(_query.text.trim());
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: AppColors.homePrimary.withValues(alpha: .22)),
      boxShadow: [
        BoxShadow(
          color: AppColors.homePrimary.withValues(alpha: .08),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    padding: const EdgeInsets.all(3),
    child: Row(
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 10, right: 7),
          child: Icon(
            Icons.search_rounded,
            size: 20,
            color: AppColors.textSecondary,
          ),
        ),
        Expanded(
          child: TextField(
            key: const ValueKey('home-search-input'),
            controller: _query,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13, height: 1.3),
            onSubmitted: (_) => _search(),
            decoration: const InputDecoration(
              hintText: '搜索岗位 / 面试 / 关键词',
              hintStyle: TextStyle(fontSize: 13, color: AppColors.homeMuted),
              isDense: true,
              filled: false,
              contentPadding: EdgeInsets.symmetric(vertical: 7),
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
            minimumSize: const Size(60, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: const StadiumBorder(),
          ),
          child: const Text('搜索', style: TextStyle(fontSize: 13)),
        ),
      ],
    ),
  );
}
