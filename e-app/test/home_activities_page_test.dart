import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_activities_page.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/models/home_activity.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_activities_test.dart' show ActivityFixture;
import 'support/home_fixture.dart';

class TimelineFixture extends HomeFixture {
  DateTime clock = DateTime.utc(2026, 12, 2, 16, 10);
  bool failing = false;
  final items = <HomeActivity>[
    HomeActivity(
      id: 'today',
      kind: HomeActivityKind.application,
      positionId: 1,
      positionTitle: '高级Java开发工程师',
      occurredAt: DateTime.utc(2026, 12, 2, 16, 5),
    ),
    HomeActivity(
      id: 'yesterday',
      kind: HomeActivityKind.interview,
      positionId: 2,
      positionTitle: '嵌入式工程师',
      occurredAt: DateTime.utc(2026, 12, 2, 15, 55),
    ),
    HomeActivity(
      id: 'earlier',
      kind: HomeActivityKind.position,
      positionId: 3,
      positionTitle: '产品经理',
      occurredAt: DateTime.utc(2026, 12, 1, 1),
    ),
  ];

  @override
  DateTime get now => clock;

  @override
  Future<HomeActivityPageData> loadActivities({String? cursor}) async {
    if (failing) throw const ApiException('连接超时');
    return HomeActivityPageData(items.reversed.toList());
  }
}

Future<void> mountTimeline(
  WidgetTester tester,
  HomeFixture source, {
  Size size = const Size(420, 1100),
  double scale = 1,
  Future<void> Function(HomeActivity)? onOpen,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(scale),
          padding: const EdgeInsets.only(top: 24, bottom: 20),
        ),
        child: HomeActivitiesPage(
          source: source,
          onOpen: onOpen ?? (_) async {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('按北京时间跨零点分组，排序正确，卡片显示一条真实事件并可跳转', (tester) async {
    final source = TimelineFixture();
    HomeActivity? opened;
    await mountTimeline(tester, source, onOpen: (item) async => opened = item);
    for (final title in ['今天（1）', '昨天（1）', '更早（1）']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('新增 1 份投递'), findsOneWidget);
    expect(find.text('新增 1 场面试'), findsOneWidget);
    expect(find.text('新发布 1 个岗位'), findsOneWidget);
    expect(find.text('5 分钟前'), findsOneWidget);
    expect(find.text('12-02 23:55'), findsOneWidget);
    final today = find.byKey(const ValueKey('activity-today'));
    final yesterday = find.byKey(const ValueKey('activity-yesterday'));
    expect(
      tester.getTopLeft(today).dy,
      lessThan(tester.getTopLeft(yesterday).dy),
    );
    await tester.tap(today);
    expect(opened?.id, 'today');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('四种筛选保留原始记录，切回全部恢复所有日期分组', (tester) async {
    await mountTimeline(tester, TimelineFixture());
    for (final (filter, id) in [
      ('application', 'today'),
      ('interview', 'yesterday'),
      ('position', 'earlier'),
    ]) {
      await tester.tap(find.byKey(ValueKey('activity-filter-$filter')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('activity-$id')), findsOneWidget);
      for (final hidden in [
        'today',
        'yesterday',
        'earlier',
      ].where((value) => value != id)) {
        expect(find.byKey(ValueKey('activity-$hidden')), findsNothing);
      }
    }
    await tester.tap(find.byKey(const ValueKey('activity-filter-all')));
    await tester.pumpAndSettle();
    for (final id in ['today', 'yesterday', 'earlier']) {
      expect(find.byKey(ValueKey('activity-$id')), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('筛选无匹配时仍可翻页找到历史记录，下拉刷新保留筛选并重置游标', (tester) async {
    final source = ActivityFixture();
    await mountTimeline(tester, source);
    await tester.tap(find.byKey(const ValueKey('activity-filter-interview')));
    await tester.pumpAndSettle();
    expect(find.text('暂未找到面试动态'), findsOneWidget);
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    expect(source.cursors, [null, 'next']);
    expect(find.byKey(const ValueKey('activity-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('activity-1')), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(source.cursors.last, isNull);
    expect(find.text('暂未找到面试动态'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('首屏加载失败可重试，无动态时显示图文空状态', (tester) async {
    final source = TimelineFixture()..failing = true;
    await mountTimeline(tester, source);
    expect(find.text('连接超时，请检查网络后重试'), findsOneWidget);
    source.failing = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('activity-today')), findsOneWidget);
    source.items.clear();
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('暂无招聘动态'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-brief-empty-art')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(900, 500), 1.0),
  ]) {
    testWidgets('动态页在 $size、字号 $scale 下布局和筛选不溢出', (tester) async {
      await mountTimeline(tester, TimelineFixture(), size: size, scale: scale);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('activity-filter-position')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('activity-earlier')),
        160,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
