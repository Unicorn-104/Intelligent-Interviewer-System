import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../interview/start_interview_invitation.dart';
import '../jobs/job_detail_page.dart';
import '../schedule/interview_appointment_detail_page.dart';
import '../talent/models/talent_detail_view_data.dart';
import '../talent/talent_detail_page.dart';
import 'home_data_source.dart';
import 'home_models.dart';
import 'widgets/home_interview_calendar.dart';
import 'widgets/home_interview_section.dart';
import 'widgets/home_interview_timeline.dart';
import 'widgets/home_section.dart';
import 'widgets/home_status.dart';
import 'widgets/interview_schedule_art.dart';
import 'widgets/interview_schedule_filters.dart';

class HomeInterviewsPage extends StatefulWidget {
  const HomeInterviewsPage({
    super.key,
    this.source,
    this.from,
    this.onOpen,
    this.onViewJob,
    this.onViewCandidate,
    this.now,
  });
  final HomeDataSource? source;
  final DateTime? from;
  final Future<void> Function(HomeInterview)? onOpen;
  final Future<void> Function(HomeInterview)? onViewJob;
  final Future<void> Function(HomeInterview)? onViewCandidate;
  final DateTime Function()? now;

  @override
  State<HomeInterviewsPage> createState() => _HomeInterviewsPageState();
}

class _HomeInterviewsPageState extends State<HomeInterviewsPage>
    with WidgetsBindingObserver {
  late final HomeDataSource _source = widget.source ?? HomeDataSource();
  final _items = <HomeInterview>[];
  DateTime? _selectedDay;
  InterviewScheduleFilter _filter = InterviewScheduleFilter.all;
  Timer? _statusTimer;
  DateTime get _now => widget.now?.call() ?? _source.now;
  int? _nextPage = 1;
  bool _loading = true;
  Object? _error;
  int _request = 0;

  DateTime _day(DateTime time) {
    final local = time.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(local.year, local.month, local.day);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _scheduleStatusUpdate();
    } else {
      _statusTimer?.cancel();
    }
  }

  void _scheduleStatusUpdate() {
    _statusTimer?.cancel();
    final ends =
        _items
            .where((item) => item.status == 0 || item.status == 1)
            .map((item) => item.endTime)
            .whereType<DateTime>()
            .where((end) => end.isAfter(_now))
            .toList()
          ..sort();
    if (ends.isEmpty) return;
    _statusTimer = Timer(ends.first.difference(_now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleStatusUpdate();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    if (!mounted || (!reset && (_loading || _nextPage == null))) return;
    final request = ++_request;
    final page = reset ? 1 : _nextPage!;
    final selected = _selectedDay;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _nextPage = 1;
      }
    });
    try {
      final HomePageSlice<HomeInterview> slice;
      if (selected == null) {
        slice = await _source.loadSchedule(page: page);
      } else {
        slice = HomePageSlice(await _source.loadInterviewsOn(selected));
      }
      if (!mounted || request != _request) return;
      if (slice.nextPage != null && slice.nextPage! <= page) {
        throw const ApiException('面试列表分页异常，请刷新后重试');
      }
      final merged = {for (final item in _items) item.id: item};
      if (!reset &&
          slice.items.isNotEmpty &&
          slice.items.every((item) => merged.containsKey(item.id)) &&
          slice.nextPage != null) {
        throw const ApiException('面试日程暂时无法继续加载，请刷新后重试');
      }
      for (final item in slice.items) {
        merged[item.id] = item;
      }
      setState(() {
        _items
          ..clear()
          ..addAll(
            merged.values.toList()
              ..sort((a, b) => a.startTime.compareTo(b.startTime)),
          );
        _nextPage = slice.nextPage;
      });
      _scheduleStatusUpdate();
    } catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _selectDay(DateTime? date) {
    final day = date == null
        ? null
        : DateTime.utc(date.year, date.month, date.day);
    if (day == _selectedDay) return;
    setState(() {
      _selectedDay = day;
    });
    unawaited(_load(reset: true));
  }

  Widget _calendar() => Container(
    key: const ValueKey('home-interviews-calendar-panel'),
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFEFFFF), Color(0xFFF3F7FF)],
      ),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white),
      boxShadow: [
        BoxShadow(
          color: AppColors.homePrimary.withValues(alpha: .04),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: HomeInterviewCalendar(
      selectedDate: _selectedDay ?? _day(_source.now),
      today: _day(_source.now),
      scheduleStyle: true,
      onToday: () => _selectDay(_day(_source.now)),
      onDateSelected: (day) =>
          _selectDay(DateUtils.isSameDay(day, _selectedDay) ? null : day),
      highlightSelection: _selectedDay != null,
      child: const SizedBox.shrink(),
    ),
  );

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 16, 12),
    child: Row(
      children: [
        IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.black),
        ),
        const SizedBox(width: 4),
        const Expanded(
          child: Text(
            '面试日程',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.black,
              height: 1.3,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _timeline(List<HomeInterview> visible) => Container(
    key: const ValueKey('home-interviews-timeline-panel'),
    padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
    decoration: BoxDecoration(
      color: AppColors.canvas.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white),
    ),
    child: Column(
      children: [
        for (final (index, item) in visible.indexed) ...[
          if (_selectedDay == null &&
              (index == 0 ||
                  _day(item.startTime) != _day(visible[index - 1].startTime)) &&
              (_day(item.startTime) != _day(_now) ||
                  _day(visible.first.startTime) !=
                      _day(visible.last.startTime)))
            _dayHeading(_day(item.startTime)),
          HomeInterviewTimeline(
            interview: item,
            isLast: index == visible.length - 1,
            now: _now,
            child: HomeInterviewRow(
              interview: item,
              scheduleStyle: true,
              now: widget.now ?? () => _source.now,
              rescheduleSource: _source.candidateActionsSource,
              onRescheduled: () => _load(reset: true),
              onViewCandidate: item.candidateId == null
                  ? null
                  : () async {
                      if (widget.onViewCandidate != null) {
                        await widget.onViewCandidate!(item);
                      } else {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => TalentDetailPage(
                              talent: {
                                'talentId': item.candidateId,
                                'name': item.candidate,
                              },
                              jobContext: item.positionId == null
                                  ? null
                                  : TalentJobContext(
                                      positionId: item.positionId!,
                                      title: item.position,
                                      applicationId: item.applicationId,
                                    ),
                            ),
                          ),
                        );
                      }
                      if (mounted) await _load(reset: true);
                    },
              onViewJob: item.positionId == null
                  ? null
                  : () async {
                      if (widget.onViewJob != null) {
                        await widget.onViewJob!(item);
                      } else {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => JobDetailPage(
                              job: {
                                'posId': item.positionId,
                                'title': item.position,
                              },
                            ),
                          ),
                        );
                      }
                      if (mounted) await _load(reset: true);
                    },
              onOpen: () async {
                if (widget.onOpen != null) {
                  await widget.onOpen!(item);
                } else {
                  await startInterviewInvitation(context, item);
                }
                if (mounted) await _load(reset: true);
              },
              onViewDetails: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        InterviewAppointmentDetailPage(appointment: item.raw),
                  ),
                );
                if (mounted) await _load(reset: true);
              },
            ),
          ),
        ],
      ],
    ),
  );

  Widget _dayHeading(DateTime day) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 2, 12, 12),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        '${day.year}年${day.month}月${day.day}日',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.homeMuted,
        ),
      ),
    ),
  );

  Widget _empty() => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.homeBorder),
    ),
    child: Column(
      children: [
        HomeInterviewEmptyState(
          title: _filter != InterviewScheduleFilter.all
              ? '暂无${_filter.label}的面试'
              : _selectedDay != null
              ? '当日暂无面试安排'
              : '暂无面试安排',
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visible = _items
        .where((item) => _filter.matches(item, _now))
        .toList();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: AppColors.homeBackground,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.homeBackground,
        body: InterviewScheduleBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                _header(),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => _load(reset: true),
                    child: ListView(
                      key: const PageStorageKey('home-interviews-list'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                      children: [
                        _calendar(),
                        InterviewScheduleFilters(
                          selected: _filter,
                          onSelected: (filter) =>
                              setState(() => _filter = filter),
                        ),
                        const SizedBox(height: 16),
                        if (_items.isEmpty && _loading)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: HomeSkeleton(),
                          )
                        else if (visible.isEmpty && !_loading && _error == null)
                          _empty()
                        else if (visible.isNotEmpty)
                          _timeline(visible),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: HomeStatus(
                              message: '',
                              error: _error,
                              onRetry: () => _load(reset: _items.isEmpty),
                            ),
                          ),
                        if (_loading && _items.isNotEmpty)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(),
                            ),
                          )
                        else if (_nextPage != null &&
                            !_loading &&
                            _error == null)
                          OutlinedButton(
                            onPressed: _load,
                            child: Text(
                              _filter == InterviewScheduleFilter.all
                                  ? '加载更多'
                                  : '继续查找更多日程',
                            ),
                          )
                        else if (visible.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              '已显示全部',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.homeMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
