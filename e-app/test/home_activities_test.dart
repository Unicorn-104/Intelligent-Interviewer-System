import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_activities_page.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/models/home_activity.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'enterprise_home_page_test.dart' show mount;
import 'support/home_fixture.dart';

HomeActivity event(String id, HomeActivityKind kind) => HomeActivity(
  id: id,
  kind: kind,
  positionId: 5,
  positionTitle: '测试岗位',
  occurredAt: DateTime.utc(2030, 1, 2, 8, 58),
);

class ActivityFixture extends HomeFixture {
  bool failing = false;
  final cursors = <String?>[];
  @override
  Future<HomeActivityPageData> loadActivities({String? cursor}) async {
    cursors.add(cursor);
    if (failing) throw const ApiException('连接超时');
    return cursor == null
        ? HomeActivityPageData([
            event('1', HomeActivityKind.application),
          ], nextCursor: 'next')
        : HomeActivityPageData([event('2', HomeActivityKind.interview)]);
  }
}

void main() {
  test('解析服务端统计、负增长与时区；数据缺失不能伪造零值', () async {
    final source = HomeDataSource(
      todayLoader: () async => {
        'date': '2030-01-02',
        'asOf': '2030-01-02T17:00:00+08:00',
        'stats': {
          'applications': {'count': 0, 'change': -2},
          'interviews': {'count': 3, 'change': 1},
          'positions': {'count': 1, 'change': 0},
        },
        'briefs': [],
      },
    );
    final data = await source.loadToday();
    expect(data.metrics[HomeActivityKind.application]!.count, 0);
    expect(data.metrics[HomeActivityKind.application]!.change, -2);
    expect(data.asOf.toUtc(), DateTime.utc(2030, 1, 2, 9));
    expect(
      () => HomeTodayOverview.fromJson({'stats': {}}),
      throwsA(isA<ApiException>()),
    );
    expect(
      event(
        '1',
        HomeActivityKind.application,
      ).timeLabel(DateTime.utc(2030, 1, 2, 9)),
      '2 分钟前',
    );
  });

  testWidgets('快讯进入全部动态，返回后刷新今日概览', (tester) async {
    final source = HomeFixture()
      ..briefs = [
        HomeActivityBrief(
          count: 3,
          latest: event('1', HomeActivityKind.application),
        ),
      ];
    await mount(tester, source);
    expect(
      find.byKey(const ValueKey('home-brief-application')),
      findsOneWidget,
    );
    expect(find.text('新增 3 份岗位投递，最新：测试岗位', findRichText: true), findsOneWidget);
    final all = find.text('查看全部动态');
    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(find.byType(HomeActivitiesPage), findsOneWidget);
    expect(find.byKey(const ValueKey('activity-1')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(source.todayCalls, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('游标翻页失败保留列表，重试沿用游标，刷新重置游标', (tester) async {
    final source = ActivityFixture();
    HomeActivity? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HomeActivitiesPage(
          source: source,
          onOpen: (item) async {
            opened = item;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    source.failing = true;
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('activity-1')), findsOneWidget);
    expect(find.text('连接超时，请检查网络后重试'), findsOneWidget);
    source.failing = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(source.cursors, [null, 'next', 'next']);
    await tester.tap(find.byKey(const ValueKey('activity-2')));
    expect(opened!.kind, HomeActivityKind.interview);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(source.cursors.last, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('320dp 带三条快讯在 $scale 字号下不溢出', (tester) async {
      final source = HomeFixture()
        ..briefs = [
          for (final kind in HomeActivityKind.values)
            HomeActivityBrief(count: 12, latest: event(kind.value, kind)),
        ];
      await mount(tester, source, size: const Size(320, 640), textScale: scale);
      expect(find.byKey(const ValueKey('home-brief-position')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
