import '../../../../core/network/api_exception.dart';

int _count(Object? value, {bool signed = false}) {
  final number = int.tryParse('$value');
  if (number == null || (!signed && number < 0)) {
    throw const ApiException('招聘动态数据格式不正确');
  }
  return number;
}

enum HomeActivityKind {
  application('application', '新增投递', '份岗位投递'),
  interview('interview', '新增面试', '场面试'),
  position('position', '新发布岗位', '个新岗位');

  const HomeActivityKind(this.value, this.label, this.unit);
  final String value, label, unit;
  static HomeActivityKind parse(Object? value) => values.firstWhere(
    (kind) => kind.value == value,
    orElse: () => throw const ApiException('未知的招聘动态类型'),
  );
}

class HomeTodayMetric {
  const HomeTodayMetric(this.count, this.change);
  factory HomeTodayMetric.fromJson(Map data) => HomeTodayMetric(
    _count(data['count']),
    _count(data['change'], signed: true),
  );
  final int count, change;
}

class HomeActivity {
  const HomeActivity({
    required this.id,
    required this.kind,
    required this.positionId,
    required this.positionTitle,
    required this.occurredAt,
  });
  factory HomeActivity.fromJson(Map data) {
    final time = DateTime.tryParse('${data['occurredAt']}');
    final id = data['id']?.toString() ?? '';
    final positionId = _count(data['positionId']);
    if (time == null || id.isEmpty || positionId == 0) {
      throw const ApiException('招聘动态数据不完整');
    }
    return HomeActivity(
      id: id,
      kind: HomeActivityKind.parse(data['kind']),
      positionId: positionId,
      positionTitle: '${data['positionTitle'] ?? '未命名岗位'}',
      occurredAt: time,
    );
  }
  final String id, positionTitle;
  final HomeActivityKind kind;
  final int positionId;
  final DateTime occurredAt;
  String timeLabel(DateTime now) {
    final age = now.difference(occurredAt);
    if (age.isNegative || age.inMinutes < 1) return '刚刚';
    if (age.inHours < 1) return '${age.inMinutes} 分钟前';
    if (age.inDays < 1) return '${age.inHours} 小时前';
    final local = occurredAt.toUtc().add(const Duration(hours: 8));
    return '${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

class HomeActivityBrief {
  const HomeActivityBrief({required this.count, required this.latest});
  final int count;
  final HomeActivity latest;
}

class HomeTodayOverview {
  const HomeTodayOverview({
    required this.date,
    required this.asOf,
    required this.metrics,
    required this.briefs,
  });
  factory HomeTodayOverview.fromJson(Map data) {
    final date = DateTime.tryParse('${data['date']}');
    final asOf = DateTime.tryParse('${data['asOf']}');
    final stats = data['stats'];
    final briefs = data['briefs'];
    if (date == null || asOf == null || stats is! Map || briefs is! List) {
      throw const ApiException('今日概览数据格式不正确');
    }
    return HomeTodayOverview(
      date: date,
      asOf: asOf,
      metrics: {
        for (final (kind, key) in [
          (HomeActivityKind.application, 'applications'),
          (HomeActivityKind.interview, 'interviews'),
          (HomeActivityKind.position, 'positions'),
        ])
          kind: stats[key] is Map
              ? HomeTodayMetric.fromJson(stats[key] as Map)
              : throw const ApiException('今日统计数据缺失'),
      },
      briefs: briefs.map((row) {
        if (row is! Map || row['latest'] is! Map) {
          throw const ApiException('动态快讯格式不正确');
        }
        final latest = HomeActivity.fromJson(row['latest'] as Map);
        if (HomeActivityKind.parse(row['kind']) != latest.kind) {
          throw const ApiException('动态类型不一致');
        }
        return HomeActivityBrief(count: _count(row['count']), latest: latest);
      }).toList(),
    );
  }
  final DateTime date, asOf;
  final Map<HomeActivityKind, HomeTodayMetric> metrics;
  final List<HomeActivityBrief> briefs;
}

class HomeActivityPageData {
  const HomeActivityPageData(this.items, {this.nextCursor});
  factory HomeActivityPageData.fromJson(Map data) {
    final rows = data['items'];
    final cursor = data['nextCursor'];
    if (rows is! List ||
        (cursor != null && (cursor is! String || cursor.isEmpty))) {
      throw const ApiException('招聘动态分页格式不正确');
    }
    return HomeActivityPageData(
      rows.map((row) {
        if (row is! Map) throw const ApiException('招聘动态格式不正确');
        return HomeActivity.fromJson(row);
      }).toList(),
      nextCursor: cursor as String?,
    );
  }
  final List<HomeActivity> items;
  final String? nextCursor;
}
