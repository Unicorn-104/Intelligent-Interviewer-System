import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import 'home_data_source.dart';
import 'models/home_activity.dart';
import 'widgets/home_status.dart';
import 'widgets/home_section.dart';
import 'widgets/home_activity_header.dart';
import 'widgets/home_activity_card.dart';
import 'widgets/home_brief_empty_state.dart';

class HomeActivitiesPage extends StatefulWidget {
  const HomeActivitiesPage({
    super.key,
    required this.source,
    required this.onOpen,
  });
  final HomeDataSource source;
  final Future<void> Function(HomeActivity) onOpen;
  @override
  State<HomeActivitiesPage> createState() => _HomeActivitiesPageState();
}

class _HomeActivitiesPageState extends State<HomeActivitiesPage> {
  final _items = <HomeActivity>[];
  String? _cursor;
  bool _loading = false;
  bool _hasMore = true;
  Object? _error;
  int _request = 0;
  HomeActivityKind? _kind;
  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_hasMore)) return;
    final request = ++_request;
    final cursor = reset ? null : _cursor;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.source.loadActivities(cursor: cursor);
      if (!mounted || request != _request) return;
      if (page.nextCursor != null &&
          (page.nextCursor == cursor || page.items.isEmpty)) {
        throw const ApiException('动态分页异常，请刷新后重试');
      }
      final merged = {
        if (!reset)
          for (final item in _items) item.id: item,
      };
      if (!reset &&
          page.items.isNotEmpty &&
          page.items.every((item) => merged.containsKey(item.id))) {
        throw const ApiException('动态数据重复，请刷新后重试');
      }
      for (final item in page.items) {
        merged[item.id] = item;
      }
      setState(() {
        _items
          ..clear()
          ..addAll(merged.values);
        _cursor = page.nextCursor;
        _hasMore = _cursor != null;
      });
    } catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  DateTime _localDay(DateTime time) {
    final local = time.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(local.year, local.month, local.day);
  }

  String _groupLabel(HomeActivity item, DateTime today) {
    final day = _localDay(item.occurredAt);
    if (day == today) return '今天';
    if (day == today.subtract(const Duration(days: 1))) return '昨天';
    if (day.isAfter(today)) return '${day.month}月${day.day}日';
    return '更早';
  }

  String _timeLabel(HomeActivity item, DateTime now, DateTime today) {
    if (_localDay(item.occurredAt) == today) return item.timeLabel(now);
    final local = item.occurredAt.toUtc().add(const Duration(hours: 8));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.source.now;
    final today = _localDay(now);
    // Filter the records already fetched by the existing cursor API. More
    // records remain available through the same pagination control.
    final visible =
        _items.where((item) => _kind == null || item.kind == _kind).toList()
          ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final groups = <String, List<HomeActivity>>{};
    for (final item in visible) {
      groups.putIfAbsent(_groupLabel(item, today), () => []).add(item);
    }
    final builders = <WidgetBuilder>[
      (_) => HomeActivityHeader(onBack: () => Navigator.of(context).maybePop()),
      (_) => HomeActivityFilters(
        selected: _kind,
        onSelected: (kind) => setState(() => _kind = kind),
      ),
      if (_items.isEmpty && _loading)
        (_) => const Padding(padding: EdgeInsets.all(20), child: HomeSkeleton())
      else if (visible.isEmpty && _error == null)
        (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: HomeBriefEmptyState(
            title: _kind == null
                ? '暂无招聘动态'
                : '${_hasMore ? '暂未找到' : '暂无'}$_filterName动态',
            message: _hasMore ? '可以查看更多记录，或切换其他类型' : '后续的招聘进展会在这里汇总',
          ),
        ),
      for (final group in groups.entries) ...[
        (_) => HomeActivityGroupHeading(
          label: group.key,
          count: group.value.length,
          earlier: group.key == '更早',
        ),
        for (final (index, item) in group.value.indexed)
          (_) => HomeActivityTimelineCard(
            activity: item,
            timeLabel: _timeLabel(item, now, today),
            isLast: index == group.value.length - 1,
            onOpen: () => widget.onOpen(item),
          ),
      ],
      if (_error != null)
        (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: HomeStatus(
            message: '',
            error: _error,
            onRetry: () => _load(reset: _items.isEmpty),
          ),
        ),
      if (_loading && _items.isNotEmpty)
        (_) => const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_hasMore && _items.isNotEmpty)
        (_) => Padding(
          padding: const EdgeInsets.fromLTRB(38, 12, 16, 12),
          child: OutlinedButton(
            key: const ValueKey('home-activities-more'),
            onPressed: _load,
            child: const Text('加载更多'),
          ),
        )
      else if (visible.isNotEmpty)
        (_) => const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            '已显示全部动态',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.homeMuted),
          ),
        ),
    ];
    return Scaffold(
      backgroundColor: AppColors.homeBackground,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFEAF2FF),
              AppColors.homeBackground,
              Color(0xFFEDF3FF),
            ],
          ),
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => _load(reset: true),
            child: ListView.builder(
              key: const PageStorageKey('home-activities-list'),
              padding: const EdgeInsets.only(bottom: 20),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: builders.length,
              itemBuilder: (context, index) => builders[index](context),
            ),
          ),
        ),
      ),
    );
  }

  String get _filterName => switch (_kind) {
    HomeActivityKind.application => '投递',
    HomeActivityKind.interview => '面试',
    HomeActivityKind.position => '岗位发布',
    null => '招聘',
  };
}
