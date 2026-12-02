import '../features/jobs/presentation/application_resume_picker.dart';
import 'package:flutter/material.dart';

import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../features/auth/domain/auth_session.dart';
import '../features/jobs/data/job_api.dart';
import '../features/applications/presentation/application_screen.dart';
import '../features/applications/presentation/application_detail_screen.dart';
import '../features/interviews/data/interview_api.dart';
import '../features/interviews/domain/interview_schedule.dart';
import '../features/interviews/presentation/interview_calendar.dart';
import '../features/interviews/presentation/interview_controller.dart';
import '../features/interviews/presentation/interview_detail_screen.dart';
import '../models/job.dart';
import '../theme/app_theme.dart';
import '../widgets/job_card.dart';
import '../widgets/home_discovery.dart';
import '../widgets/async_state_card.dart';
import 'search_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.session,
    required this.onOpenMessages,
    required this.onLoginRequired,
    required this.unreadCount,
  });

  final AuthSession? session;
  final VoidCallback onOpenMessages;
  final VoidCallback onLoginRequired;
  final int unreadCount;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final ApiClient _client;
  late final JobApi _api;
  late final InterviewController _interviews;
  HomeFeed? _feed;
  String? _error;
  String? _filter;
  int? _applyingPositionId;

  static const _guestSession = AuthSession(
    token: '',
    userId: 0,
    userName: '游客',
    nickName: '游客',
  );

  static const _filters = <(String, String?)>[
    ('推荐', null),
    ('最新发布', 'latest'),
    ('高薪急招', 'urgent'),
    ('NLP', 'nlp'),
    ('大型企业', 'large'),
  ];

  @override
  void initState() {
    super.initState();
    _client = ApiClient();
    _api = JobApi(_client);
    _interviews = InterviewController(
      InterviewApi(_client),
      widget.session?.token ?? '',
    );
    if (widget.session != null) {
      _interviews.load();
    }
    _load();
  }

  @override
  void dispose() {
    _interviews.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _load({String? filter, bool updateFilter = false}) async {
    if (updateFilter) {
      setState(() {
        _filter = filter;
        _error = null;
        _feed = null;
      });
    } else {
      setState(() => _error = null);
    }
    // 游客首页只展示公开入口；个性化推荐需要登录，岗位浏览通过搜索框进入。
    if (widget.session == null) {
      if (mounted) {
        setState(() {
          _feed = const HomeFeed(
            newOpportunityCount: 0,
            highMatchCount: 0,
            jobs: [],
            applications: [],
          );
        });
      }
      return;
    }
    try {
      final feed = await _api.fetchHome(
        widget.session!.token,
        filter: filter ?? _filter,
      );
      if (mounted) setState(() => _feed = feed);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  void _openSearch({String? keyword, bool openFilters = false, String? sort}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(
          session: widget.session ?? _guestSession,
          initialKeyword: keyword,
          initialSort: sort,
          openFilters: openFilters,
        ),
      ),
    );
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _load(),
      if (widget.session != null) _interviews.load(),
    ]);
  }

  Future<void> _openApplications() async {
    if (widget.session == null) return widget.onLoginRequired();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ApplicationScreen(session: widget.session!),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openApplication(int id) async {
    if (widget.session == null) return widget.onLoginRequired();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ApplicationDetailScreen(
          session: widget.session!,
          applicationId: id,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openInterview(InterviewSchedule item) async {
    if (widget.session == null) return widget.onLoginRequired();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            InterviewDetailScreen(session: widget.session!, appointment: item),
      ),
    );
    if (mounted) await _interviews.load();
  }

  Future<bool> _apply(Job job) async {
    if (widget.session == null) {
      widget.onLoginRequired();
      return false;
    }
    final resumeId = await chooseApplicationResume(
      context,
      token: widget.session?.token ?? '',
      job: job,
    );
    if (!mounted || resumeId == null) return false;

    setState(() => _applyingPositionId = job.positionId);
    try {
      await _api.apply(
        widget.session?.token ?? '',
        job.positionId,
        resumeId: resumeId,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('投递成功，可在首页查看最新进度')));
      }
      return true;
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
      return false;
    } finally {
      if (mounted) setState(() => _applyingPositionId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primarySoft.withValues(alpha: 0.55),
            AppColors.canvas,
            AppColors.background,
          ],
        ),
      ),
      child: RefreshIndicator(
        onRefresh: _refreshAll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: HomeGreeting(
                name: widget.session?.nickName ?? '游客',
                onMessages: widget.onOpenMessages,
                unreadCount: widget.unreadCount,
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              sliver: SliverList.list(
                children: [
                  HomeSearchEntry(onTap: _openSearch),
                  const SizedBox(height: 16),
                  HomeOpportunityBanner(
                    onTap: () => _openSearch(sort: 'salary'),
                  ),
                  const SizedBox(height: 20),
                  HomeSectionHeading(
                    title: '推荐职位',
                    action: '查看更多',
                    onAction: _openSearch,
                  ),
                  const SizedBox(height: 4),
                  _FilterBar(
                    selected: _filter,
                    filters: _filters,
                    onSelected: (value) =>
                        _load(filter: value, updateFilter: true),
                  ),
                  const SizedBox(height: 12),
                  ..._buildRecommendationContent(),
                  if (widget.session != null) ...[
                    const SizedBox(height: 16),
                    HomeSectionHeading(
                      title: '我的投递',
                      action: '查看全部',
                      onAction: _openApplications,
                    ),
                    const SizedBox(height: 12),
                    if (_feed != null && _feed!.applications.isEmpty)
                      const AsyncStateCard(
                        icon: Icons.send_outlined,
                        title: '还没有投递记录',
                        message: '找到心仪的岗位后，进入职位详情投递简历。',
                      ),
                    for (final application
                        in _feed?.applications ?? <ApplicationSummary>[]) ...[
                      InkWell(
                        onTap: () =>
                            _openApplication(application.applicationId),
                        child: _ApplicationCard(application: application),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.xxl),
                  if (widget.session != null)
                    InterviewCalendar(
                      controller: _interviews,
                      onOpen: _openInterview,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRecommendationContent() {
    if (widget.session == null) {
      return [_GuestRecommendationCard(onLogin: widget.onLoginRequired)];
    }
    if (_error != null) {
      return [
        AsyncStateCard(
          icon: Icons.wifi_off_rounded,
          title: '首页加载失败',
          message: _error!,
          onRetry: _load,
        ),
      ];
    }
    if (_feed == null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 34),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_feed!.jobs.isEmpty) {
      return [
        AsyncStateCard(
          icon: Icons.work_outline_rounded,
          title: '暂时没有匹配岗位',
          message: '完善简历和求职意向后，AI 会为你推荐更合适的机会。',
          actionLabel: '搜索更多岗位',
          onRetry: _openSearch,
        ),
      ];
    }
    return [
      for (final job in _feed!.jobs) ...[
        JobCard(
          key: ValueKey(job.positionId),
          job: job,
          session: widget.session ?? _guestSession,
          onApply: _apply,
          applying: _applyingPositionId == job.positionId,
          homeStyle: true,
          onLoginRequired: widget.onLoginRequired,
        ),
        const SizedBox(height: 12),
      ],
    ];
  }
}

class _GuestRecommendationCard extends StatelessWidget {
  const _GuestRecommendationCard({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          children: [
            const Icon(Icons.lock_outline, size: 30),
            const SizedBox(height: 12),
            Text(
              '登录后 AI 推荐',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '登录后即可获得基于简历和求职意向的个性化岗位推荐。',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: onLogin, child: const Text('登录')),
          ],
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selected,
    required this.filters,
    required this.onSelected,
  });
  final String? selected;
  final List<(String, String?)> filters;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final item in filters) ...[
            FilterChip(
              label: Text(item.$1),
              selected: selected == item.$2,
              showCheckmark: false,
              side: BorderSide.none,
              backgroundColor: Colors.transparent,
              selectedColor: AppColors.primarySoft,
              shape: const StadiumBorder(),
              labelStyle: TextStyle(
                color: selected == item.$2
                    ? AppColors.interactive
                    : AppColors.bodySoft,
                fontSize: 12,
                fontWeight: selected == item.$2
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
              onSelected: (_) => onSelected(item.$2),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({required this.application});
  final ApplicationSummary application;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HomeVisuals.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              height: 46,
              child: CircularProgressIndicator(
                value: application.progress,
                strokeWidth: 5,
                backgroundColor: AppColors.primarySoft,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    application.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    application.company,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              application.statusLabel,
              style: const TextStyle(
                color: AppColors.interactive,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
