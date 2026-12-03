import 'package:flutter/material.dart';

import '../models/job.dart';
import '../core/network/api_client.dart';
import '../features/auth/domain/auth_session.dart';
import '../features/companies/presentation/company_screen.dart';
import '../features/jobs/data/job_api.dart';
import '../features/jobs/data/job_favorite_api.dart';
import '../features/jobs/presentation/job_favorite_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/async_state_card.dart';
import '../widgets/job_detail_visuals.dart';

class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({
    super.key,
    required this.job,
    required this.session,
    this.onApply,
    this.favoriteApi,
  });

  final Job job;
  final AuthSession session;
  final Future<bool> Function(Job job)? onApply;
  final JobFavoriteApi? favoriteApi;

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  bool _applying = false;
  bool _applied = false;
  final _client = ApiClient();
  late final JobFavoriteController _favorite;

  Job get job => widget.job;

  @override
  void initState() {
    super.initState();
    _applied = job.applied;
    _favorite = JobFavoriteController(
      widget.favoriteApi ?? JobFavoriteApi(_client),
      widget.session.token,
      job.positionId,
    );
    if (widget.session.token.isNotEmpty) _favorite.load();
    if (widget.session.token.isNotEmpty) _recordView();
  }

  /// 记录「看过」：仅登录求职者，服务端去重；失败不影响详情展示。
  Future<void> _recordView() async {
    try {
      await JobApi(_client).recordView(widget.session.token, job.positionId);
    } catch (_) {
      // 统计失败不阻断岗位查看。
    }
  }

  @override
  void dispose() {
    _favorite.dispose();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _favorite,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFDFF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFCFDFF),
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Color(0xFF102653)),
        title: const Text(
          '职位详情',
          style: TextStyle(
            color: Color(0xFF102653),
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (widget.session.token.isNotEmpty)
            IconButton(
              tooltip: !_favorite.loaded
                  ? '重试加载收藏状态'
                  : _favorite.favorited
                  ? '取消收藏职位'
                  : '收藏职位',
              isSelected: _favorite.loaded && _favorite.favorited,
              onPressed: _favorite.loading || _favorite.saving
                  ? null
                  : !_favorite.loaded
                  ? _favorite.load
                  : _toggleFavorite,
              selectedIcon: const Icon(
                Icons.bookmark,
                color: AppColors.interactive,
              ),
              icon: _favorite.loading || _favorite.saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bookmark_border),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          if (widget.session.token.isNotEmpty && _favorite.error != null)
            AsyncStateCard(
              title: '收藏状态加载失败',
              message: _favorite.error!,
              onRetry: _favorite.load,
            ),
          if (!job.available)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md),
              child: Text(
                '该职位暂不可投递',
                style: TextStyle(color: AppColors.bodySoft),
              ),
            ),
          JobDetailHeader(job: job),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFEDF6FF), Color(0xFFD7E9FF)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  color: AppColors.interactive,
                  size: 27,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI 匹配度 ${job.matchLabel}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.interactive,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        job.matchAvailable
                            ? '简历与岗位要求契合度较高，建议投递。AI 结果仅供参考。'
                            : '暂未提供匹配评估，请结合岗位要求判断是否投递。',
                        style: const TextStyle(
                          color: Color(0xFF4B6485),
                          fontSize: 13,
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const JobDetailSectionTitle(
            icon: Icons.description_outlined,
            title: '职位描述',
          ),
          const SizedBox(height: 10),
          Text(
            job.description?.isNotEmpty == true
                ? job.description!
                : '岗位职责和详细说明由招聘企业持续完善，请以招聘方最新信息为准。',
            style: const TextStyle(
              color: Color(0xFF102653),
              fontSize: 14,
              height: 1.8,
            ),
          ),
          const SizedBox(height: 24),
          const JobDetailSectionTitle(
            icon: Icons.assignment_turned_in_outlined,
            title: '任职要求',
          ),
          const SizedBox(height: 10),
          if (job.tags.isEmpty)
            const Text('具体任职要求请与招聘方进一步确认。')
          else
            for (final tag in job.tags)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 9, right: 9, left: 3),
                      child: Icon(
                        Icons.circle,
                        size: 6,
                        color: AppColors.interactive,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '熟悉或掌握 $tag',
                        style: const TextStyle(
                          color: Color(0xFF102653),
                          fontSize: 14,
                          height: 1.7,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 24),
          Card(
            elevation: 0,
            color: Colors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Stack(
              children: [
                const Positioned(
                  right: 8,
                  bottom: 0,
                  width: 116,
                  height: 68,
                  child: CustomPaint(painter: JobCompanyBackdrop()),
                ),
                ListTile(
                  onTap: job.companyId != null && job.companyId! > 0
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CompanyScreen(
                              session: widget.session,
                              companyId: job.companyId!,
                            ),
                          ),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  leading: CircleAvatar(
                    radius: 21,
                    backgroundColor: job.accent,
                    child: Text(
                      job.company.isEmpty ? '企' : job.company.substring(0, 1),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  title: Text(
                    job.company,
                    style: const TextStyle(
                      color: Color(0xFF102653),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          job.companyVerified
                              ? Icons.verified
                              : Icons.shield_outlined,
                          color: job.companyVerified
                              ? AppColors.interactive
                              : AppColors.muted,
                          size: 15,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            job.companyVerified ? '认证企业' : '企业信息待认证',
                            style: const TextStyle(
                              color: Color(0xFF8290A6),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: Color(0xFF102653),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: widget.session.token.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: const StadiumBorder(),
                  disabledBackgroundColor: const Color(0xFFE0E5ED),
                  disabledForegroundColor: const Color(0xFF8793A5),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed:
                    _applied ||
                        _applying ||
                        !job.available ||
                        widget.onApply == null
                    ? null
                    : _apply,
                child: _applying
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _applied
                            ? '已投递'
                            : !job.available
                            ? '暂不可投递'
                            : '立即投递',
                      ),
              ),
            ),
    );
  }

  Future<void> _toggleFavorite() async {
    final message = await _favorite.toggle();
    if (mounted && message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _apply() async {
    setState(() => _applying = true);
    final success = await widget.onApply!(job);
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (success) _applied = true;
    });
  }
}
