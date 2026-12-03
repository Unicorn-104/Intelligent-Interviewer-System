import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import 'home_data_source.dart';
import 'models/home_activity.dart';
import 'widgets/home_status.dart';
import 'widgets/home_section.dart';
import 'widgets/home_today_section.dart';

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

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.homeBackground,
    appBar: AppBar(title: const Text('全部招聘动态')),
    body: SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.all(20),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_items.isEmpty && _loading)
              const HomeSkeleton()
            else if (_items.isEmpty && _error == null)
              const HomeStatus(message: '暂无招聘动态', icon: Icons.campaign_outlined)
            else
              for (final item in _items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: AppColors.homeBorder),
                    ),
                    child: ListTile(
                      key: ValueKey('activity-${item.id}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Icon(item.kind.icon, color: item.kind.color),
                      title: Text(
                        item.kind.label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${item.positionTitle}\n${item.timeLabel(widget.source.now)}',
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.7,
                          color: AppColors.homeMuted,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.homeMuted,
                      ),
                      onTap: () => widget.onOpen(item),
                    ),
                  ),
                ),
            if (_error != null)
              HomeStatus(
                message: '',
                error: _error,
                onRetry: () => _load(reset: _items.isEmpty),
              ),
            if (_loading && _items.isNotEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_hasMore && _items.isNotEmpty)
              OutlinedButton(
                key: const ValueKey('home-activities-more'),
                onPressed: _load,
                child: const Text('加载更多'),
              )
            else if (_items.isNotEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  '已显示全部动态',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.homeMuted),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
