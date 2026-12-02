import 'dart:async';

import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../interview/start_interview_invitation.dart';
import '../jobs/job_detail_page.dart';
import '../jobs/jobs_page.dart';
import '../jobs/job_interviews_page.dart';
import '../talent/talent_detail_page.dart';
import '../talent/models/talent_detail_view_data.dart';
import 'home_data_source.dart';
import 'home_lists_page.dart';
import 'home_models.dart';
import 'home_search_page.dart';
import 'widgets/home_header.dart';
import 'widgets/home_recruiting_art.dart';
import 'widgets/home_applications_section.dart';
import 'home_activities_page.dart';
import 'models/home_activity.dart';
import 'widgets/home_today_section.dart';
import 'widgets/home_interview_calendar.dart';
import 'widgets/home_interview_preview.dart';
import 'widgets/home_section.dart';
import 'widgets/home_status.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onNotifications,
    required this.onFeatures,
    required this.onInterviews,
    required this.onJobs,
    this.onOpenNotices,
    this.dataSource,
    this.onStartInterview,
    this.onOpenApplication,
  });
  final VoidCallback onNotifications;
  final VoidCallback onFeatures;
  final VoidCallback onInterviews;
  final VoidCallback onJobs;
  final Future<void> Function()? onOpenNotices;
  final HomeDataSource? dataSource;
  final Future<void> Function(HomeInterview interview)? onStartInterview;
  final Future<void> Function(HomeApplication application)? onOpenApplication;
  @override
  State<HomePage> createState() => HomePageState();
}

class _HomeSectionState<T> {
  T? data;
  Object? error;
  bool loading = true;
  int request = 0;
}

class HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final HomeDataSource _source = widget.dataSource ?? HomeDataSource();
  // 首页滚动控制器，用于 Tab 重新选中时回到页面顶部
  final ScrollController _scrollController = ScrollController();
  // 回到顶部请求标志：列表可能正处于加载骨架（controller 无 client），
  // 需延迟到 hasClients 后再执行，保证数据回来后也能回到顶部。
  bool _scrollTopRequested = false;
  final _identity = _HomeSectionState<HomeIdentity>();
  final _unread = _HomeSectionState<int>();
  final _today = _HomeSectionState<HomeTodayOverview>();
  final _interviews = _HomeSectionState<HomePageSlice<HomeInterview>>();
  final _applications = _HomeSectionState<HomePageSlice<HomeApplication>>();
  final _calendarInterviews = _HomeSectionState<List<HomeInterview>>();
  late DateTime _selectedInterviewDate;

  DateTime get _calendarToday {
    final now = _source.now.toUtc().add(const Duration(hours: 8));
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _loadCalendarInterviews() => _load(
    _calendarInterviews,
    () => _source.loadInterviewsOn(_selectedInterviewDate),
  );

  Future<void> _selectInterviewDate(DateTime day) async {
    setState(() => _selectedInterviewDate = day);
    await _loadCalendarInterviews();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedInterviewDate = _calendarToday;
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    super.dispose();
  }

  /// 由 Shell 在首页 Tab 被选中时调用，滚动到顶部。
  Future<void> scrollToTop() async {
    _scrollTopRequested = true;
    if (!_today.loading) unawaited(_load(_today, _source.loadToday));
    _applyScrollTop();
  }

  /// 实际执行回顶；若列表尚未挂载（加载骨架），下一帧继续尝试。
  void _applyScrollTop() {
    if (!_scrollTopRequested) return;
    if (!_scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyScrollTop());
      return;
    }
    _scrollTopRequested = false;
    if (_scrollController.offset <= 0) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _load<T>(
    _HomeSectionState<T> section,
    Future<T> Function() loader,
  ) async {
    final request = ++section.request;
    setState(() {
      section.loading = true;
      section.error = null;
    });
    try {
      final result = await loader();
      if (mounted && request == section.request) {
        setState(() => section.data = result);
      }
    } catch (error) {
      if (mounted && request == section.request) {
        setState(() => section.error = error);
      }
    } finally {
      if (mounted && request == section.request) {
        setState(() => section.loading = false);
      }
    }
  }

  Future<void> _refresh() async {
    await Future.wait<void>([
      _load(_identity, _source.loadIdentity),
      _load(_unread, _source.loadUnread),
      _load(_today, _source.loadToday),
      _load(_interviews, _source.loadInterviews),
      _loadCalendarInterviews(),
      _load(_applications, _source.loadApplications),
    ]);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_load(_today, _source.loadToday));
    }
  }

  Future<void> _openActivity(HomeActivity activity) async {
    if (widget.onOpenApplication != null) {
      await widget.onOpenApplication!(
        HomeApplication({
          'posId': activity.positionId,
          'title': activity.positionTitle,
        }),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => activity.kind == HomeActivityKind.interview
            ? JobInterviewsPage(
                positionId: activity.positionId,
                positionTitle: activity.positionTitle,
              )
            : JobDetailPage(
                job: {
                  'posId': activity.positionId,
                  'title': activity.positionTitle,
                },
                initialTab: activity.kind == HomeActivityKind.application
                    ? 1
                    : 0,
              ),
      ),
    );
    if (mounted) await _load(_today, _source.loadToday);
  }

  Future<void> _moreActivities() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            HomeActivitiesPage(source: _source, onOpen: _openActivity),
      ),
    );
    if (mounted) await _load(_today, _source.loadToday);
  }

  Future<void> _notices() async {
    if (widget.onOpenNotices != null) {
      await widget.onOpenNotices!();
    } else {
      widget.onNotifications();
    }
    if (mounted) await _load(_unread, _source.loadUnread);
  }

  Future<void> _openInterview(HomeInterview interview) async {
    if (!interview.canStartAt(_source.now)) return;
    if (widget.onStartInterview == null) {
      await startInterviewInvitation(context, interview);
      if (!mounted) return;
    } else {
      await widget.onStartInterview!(interview);
    }
    if (mounted) {
      await Future.wait([
        _load(_interviews, _source.loadInterviews),
        _loadCalendarInterviews(),
        _load(_today, _source.loadToday),
      ]);
    }
  }

  Future<void> _openInterviewCandidate(HomeInterview interview) async {
    final candidateId = interview.candidateId;
    if (candidateId == null) return;
    final positionId = interview.positionId;
    // 无法唯一确定投递时 applicationId 为 null，详情页自动回退 talId 口径并隐藏投递原件入口
    final applicationId = interview.applicationId;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TalentDetailPage(
          talent: {'talentId': candidateId, 'name': interview.candidate},
          jobContext: positionId == null
              ? null
              : TalentJobContext(
                  positionId: positionId,
                  title: interview.position,
                  applicationId: applicationId,
                ),
        ),
      ),
    );
    if (mounted) {
      await Future.wait([
        _load(_interviews, _source.loadInterviews),
        _loadCalendarInterviews(),
      ]);
    }
  }

  Future<void> _openInterviewJob(HomeInterview interview) async {
    final positionId = interview.positionId;
    if (positionId == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => JobDetailPage(
          job: {'posId': positionId, 'title': interview.position},
          initialTab: 0,
        ),
      ),
    );
    if (mounted) {
      await Future.wait([
        _load(_interviews, _source.loadInterviews),
        _loadCalendarInterviews(),
      ]);
    }
  }

  Future<void> _openApplication(HomeApplication application) async {
    if (widget.onOpenApplication != null) {
      await widget.onOpenApplication!(application);
      return;
    }
    if (application.positionId == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => JobDetailPage(job: application.detail, initialTab: 1),
      ),
    );
    if (mounted) {
      await Future.wait([
        _load(_applications, _source.loadApplications),
        _load(_today, _source.loadToday),
      ]);
    }
  }

  Future<void> _moreInterviews() async {
    final local = _source.now.toUtc().add(const Duration(hours: 8));
    final from = DateTime.utc(
      local.year,
      local.month,
      local.day,
    ).subtract(const Duration(hours: 8));
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => HomeInterviewsPage(
          source: _source,
          from: from,
          onOpen: _openInterview,
          onViewJob: _openInterviewJob,
          onViewCandidate: _openInterviewCandidate,
          now: () => _source.now,
          onSchedule: widget.onInterviews,
        ),
      ),
    );
    if (mounted) {
      await Future.wait([
        _load(_interviews, _source.loadInterviews),
        _loadCalendarInterviews(),
      ]);
    }
  }

  Widget _section<T>({
    required String title,
    String? subtitle,
    required _HomeSectionState<T> state,
    required Future<T> Function() loader,
    required bool Function(T) isEmpty,
    required String empty,
    required Widget Function(T) content,
    VoidCallback? onMore,
    bool wrapInCard = true,
  }) => HomeSection(
    title: title,
    subtitle: subtitle,
    onMore: onMore,
    wrapInCard:
        wrapInCard ||
        state.loading ||
        state.error != null ||
        state.data == null ||
        isEmpty(state.data as T),
    child: state.loading
        ? const HomeSkeleton()
        : state.error != null
        ? HomeStatus(
            message: '',
            error: state.error,
            onRetry: () => _load(state, loader),
          )
        : state.data == null || isEmpty(state.data as T)
        ? HomeStatus(message: empty)
        : content(state.data as T),
  );

  List<Widget> _rows<T>(Iterable<T> items, Widget Function(T) row) => [
    for (final (index, item) in items.indexed) ...[
      if (index > 0) const Divider(height: 24),
      row(item),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final identity = _identity.error == null && !_identity.loading
        ? _identity.data
        : null;
    final greeting = switch (_source.now
        .toUtc()
        .add(const Duration(hours: 8))
        .hour) {
      < 12 => '早上好',
      < 18 => '下午好',
      _ => '晚上好',
    };
    return Scaffold(
      backgroundColor: AppColors.homeBackground,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.homeBlueSoft,
              AppColors.homeBackground,
              AppColors.homeBackground,
            ],
            stops: [0, .4, 1],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: SingleChildScrollView(
              controller: _scrollController,
              key: const PageStorageKey('enterprise-home-scroll'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HomeHeader(
                    nickname: identity?.nickname ?? '招聘伙伴',
                    greeting: greeting,
                    unread: !_unread.loading && _unread.error == null
                        ? _unread.data ?? 0
                        : 0,
                    onNotifications: _notices,
                    onFeatures: widget.onFeatures,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_identity.loading)
                          const LinearProgressIndicator()
                        else if (_identity.error != null)
                          HomeStatus(
                            message: '',
                            error: _identity.error,
                            onRetry: () =>
                                _load(_identity, _source.loadIdentity),
                          ),
                        const SizedBox(height: 6),
                        HomeSearchBar(
                          onSearch: (keyword) {
                            FocusScope.of(context).unfocus();
                            Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => keyword.isEmpty
                                    ? HomeSearchPage(
                                        onInterviews: widget.onInterviews,
                                      )
                                    : JobsPage(initialKeyword: keyword),
                              ),
                            );
                          },
                        ),
                        if (_unread.loading)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              '正在读取公告未读数…',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          )
                        else if (_unread.error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: HomeStatus(
                              message: '',
                              error: _unread.error,
                              onRetry: () => _load(_unread, _source.loadUnread),
                            ),
                          ),
                        const SizedBox(height: 16),
                        HomeSection(
                          title: '今日概览',
                          subtitle: '新的招聘动态',
                          moreLabel: '查看全部动态',
                          onMore: _moreActivities,
                          wrapInCard: false,
                          child: _today.loading
                              ? const HomeSkeleton()
                              : _today.error != null
                              ? HomeStatus(
                                  message: '',
                                  error: _today.error,
                                  onRetry: () =>
                                      _load(_today, _source.loadToday),
                                )
                              : HomeTodaySection(
                                  overview: _today.data!,
                                  now: _source.now,
                                  onOpen: _openActivity,
                                ),
                        ),
                        const SizedBox(height: 20),
                        HomeSection(
                          title: '近期面试',
                          onMore: _moreInterviews,
                          child: HomeInterviewCalendar(
                            selectedDate: _selectedInterviewDate,
                            today: _calendarToday,
                            onDateSelected: _selectInterviewDate,
                            onRefresh: _loadCalendarInterviews,
                            count:
                                !_calendarInterviews.loading &&
                                    _calendarInterviews.error == null
                                ? _calendarInterviews.data?.length
                                : null,
                            child: _calendarInterviews.loading
                                ? const HomeSkeleton()
                                : _calendarInterviews.error != null
                                ? HomeStatus(
                                    message: '',
                                    error: _calendarInterviews.error,
                                    onRetry: _loadCalendarInterviews,
                                  )
                                : _calendarInterviews.data == null ||
                                      _calendarInterviews.data!.isEmpty
                                ? const SizedBox(
                                    width: double.infinity,
                                    child: Column(
                                      children: [
                                        SizedBox(height: 8),
                                        SizedBox(
                                          width: 72,
                                          height: 58,
                                          child: HomeRecruitingArt(
                                            calendar: true,
                                          ),
                                        ),
                                        SizedBox(height: 8),
                                        Text(
                                          '当日无面试，可切换日期查看安排',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppColors.homeMuted,
                                          ),
                                        ),
                                        SizedBox(height: 10),
                                      ],
                                    ),
                                  )
                                : Column(
                                    children: _rows(
                                      _calendarInterviews.data!,
                                      (item) => HomeInterviewPreview(
                                        interview: item,
                                        now: () => _source.now,
                                        rescheduleSource:
                                            _source.candidateActionsSource,
                                        onRescheduled: () async {
                                          await Future.wait<void>([
                                            _load(
                                              _interviews,
                                              _source.loadInterviews,
                                            ),
                                            _loadCalendarInterviews(),
                                            _load(_today, _source.loadToday),
                                          ]);
                                        },
                                        onOpen: () => _openInterview(item),
                                        onViewCandidate:
                                            item.candidateId == null
                                            ? null
                                            : () =>
                                                  _openInterviewCandidate(item),
                                        onViewJob: item.positionId == null
                                            ? null
                                            : () => _openInterviewJob(item),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _section<HomePageSlice<HomeApplication>>(
                          title: '岗位投递概览',
                          state: _applications,
                          loader: _source.loadApplications,
                          isEmpty: (data) => data.items.isEmpty,
                          empty: '暂无岗位投递数据',
                          onMore: widget.onJobs,
                          wrapInCard: false,
                          content: (data) => Column(
                            children: [
                              for (final (index, item)
                                  in data.items.take(3).indexed) ...[
                                if (index > 0) const SizedBox(height: 12),
                                HomeApplicationRow(
                                  application: item,
                                  companyName: identity?.company,
                                  onOpen: () => _openApplication(item),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
