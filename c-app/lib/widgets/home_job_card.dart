import 'package:flutter/material.dart';

import '../core/network/api_client.dart';
import '../features/auth/domain/auth_session.dart';
import '../features/jobs/data/job_favorite_api.dart';
import '../features/jobs/presentation/job_favorite_controller.dart';
import '../models/job.dart';
import '../screens/job_detail_screen.dart';
import '../theme/app_theme.dart';
import 'home_discovery.dart';

class HomeJobCard extends StatefulWidget {
  const HomeJobCard({
    super.key,
    required this.job,
    required this.session,
    this.onApply,
    this.onLoginRequired,
    this.favoriteApi,
  });

  final Job job;
  final AuthSession session;
  final Future<bool> Function(Job)? onApply;
  final VoidCallback? onLoginRequired;
  final JobFavoriteApi? favoriteApi;

  @override
  State<HomeJobCard> createState() => _HomeJobCardState();
}

class _HomeJobCardState extends State<HomeJobCard> {
  final _client = ApiClient();
  late JobFavoriteController _favorite;

  @override
  void initState() {
    super.initState();
    _createFavorite();
  }

  void _createFavorite() {
    _favorite = JobFavoriteController(
      widget.favoriteApi ?? JobFavoriteApi(_client),
      widget.session.token,
      widget.job.positionId,
    );
    if (widget.session.token.isNotEmpty) _favorite.load();
  }

  @override
  void didUpdateWidget(covariant HomeJobCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.job.positionId != widget.job.positionId ||
        oldWidget.session.token != widget.session.token ||
        oldWidget.favoriteApi != widget.favoriteApi) {
      _favorite.dispose();
      _createFavorite();
    }
  }

  @override
  void dispose() {
    _favorite.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _openDetail() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => JobDetailScreen(
          job: widget.job,
          session: widget.session,
          onApply: widget.onApply,
          favoriteApi: widget.favoriteApi,
        ),
      ),
    );
    if (mounted && widget.session.token.isNotEmpty) await _favorite.load();
  }

  Future<void> _toggleFavorite() async {
    if (widget.session.token.isEmpty) {
      if (widget.onLoginRequired != null) {
        widget.onLoginRequired!();
      } else {
        _showMessage('登录后即可收藏职位');
      }
      return;
    }
    if (!_favorite.loaded || _favorite.error != null) {
      await _favorite.load();
      if (mounted && _favorite.error != null) _showMessage(_favorite.error!);
      return;
    }
    final message = await _favorite.toggle();
    if (mounted && message != null) _showMessage(message);
  }

  void _showMessage(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _favorite,
    builder: (context, _) {
      final job = widget.job;
      final busy = _favorite.loading || _favorite.saving;
      final tooltip = _favorite.loading
          ? '正在加载收藏状态'
          : widget.session.token.isNotEmpty &&
                (!_favorite.loaded || _favorite.error != null)
          ? '重试加载收藏状态'
          : _favorite.favorited
          ? '取消收藏职位'
          : '收藏职位';
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(HomeVisuals.radius),
          boxShadow: const [HomeVisuals.shadow],
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(HomeVisuals.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _favorite.saving ? null : _openDetail,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          job.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 16,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        job.salary,
                        style: const TextStyle(
                          color: AppColors.interactive,
                          fontSize: 15,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          job.company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.bodySoft,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'AI 辅助匹配，仅供参考',
                        child: Text(
                          'AI 匹配 ${job.matchLabel} · 仅供参考',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 9,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      _JobMeta(
                        icon: Icons.location_on_outlined,
                        label: job.city,
                      ),
                      _JobMeta(
                        icon: Icons.work_outline_rounded,
                        label: job.experience,
                      ),
                      _JobMeta(
                        icon: Icons.school_outlined,
                        label: job.educationLabel,
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final tag in job.tags)
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.background,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    tag,
                                    style: const TextStyle(
                                      color: AppColors.bodySoft,
                                      fontSize: 11,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tooltip,
                        isSelected: _favorite.loaded && _favorite.favorited,
                        onPressed: busy ? null : _toggleFavorite,
                        constraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 44,
                        ),
                        padding: EdgeInsets.zero,
                        color: AppColors.muted,
                        selectedIcon: _favorite.saving
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                ),
                              )
                            : const Icon(
                                Icons.star_rounded,
                                color: AppColors.interactive,
                                size: 23,
                              ),
                        icon: _favorite.saving
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                ),
                              )
                            : const Icon(Icons.star_border_rounded, size: 23),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _JobMeta extends StatelessWidget {
  const _JobMeta({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: AppColors.bodySoft),
      const SizedBox(width: 3),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.bodySoft,
            fontSize: 11,
            height: 1.2,
          ),
        ),
      ),
    ],
  );
}
