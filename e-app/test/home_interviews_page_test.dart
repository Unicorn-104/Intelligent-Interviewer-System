import 'dart:async';

import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_interviews_page.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_interview_calendar.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_models.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/home_fixture.dart';

class InterviewTimelineSource extends HomeFixture {
  DateTime? clock;
  @override
  DateTime get now => clock ?? DateTime.utc(2030, 1, 3, 1);
  bool failing = false;
  final pages = <int>[];
  final days = <DateTime>[];
  final ranges = <(DateTime?, DateTime?)>[];
  Future<List<HomeInterview>> Function(DateTime)? dayLoader;
  Future<HomePageSlice<HomeInterview>> Function(int)? scheduleLoader;

  HomeInterview item(
    int id, {
    int day = 3,
    int hour = 10,
    int status = 0,
  }) => HomeInterview(
    raw: {
      'appointmentId': id,
      'positionId': id,
      'candidateId': id,
      'candidateName': '候选人$id',
      'positionTitle': '软件开发工程师$id',
      'interviewerName': '面试官$id',
      'stageOrder': 1,
      'endTime':
          '2030-01-${day.toString().padLeft(2, '0')} ${hour.toString().padLeft(2, '0')}:45:00',
    },
    startTime: DateTime.utc(2030, 1, day, hour - 8),
    status: status,
  );

  @override
  Future<HomePageSlice<HomeInterview>> loadSchedule({
    int page = 1,
    DateTime? from,
    DateTime? to,
  }) async {
    ranges.add((from, to));
    if (scheduleLoader != null) {
      pages.add(page);
      return scheduleLoader!(page);
    }
    return loadInterviews(page: page, from: from);
  }

  @override
  Future<HomePageSlice<HomeInterview>> loadInterviews({
    int page = 1,
    int minimum = 3,
    DateTime? from,
  }) async {
    pages.add(page);
    if (failing) throw const ApiException('连接超时');
    return page == 1
        ? HomePageSlice([item(2, day: 4), item(1)], nextPage: 2)
        : HomePageSlice([item(2, day: 4), item(3, day: 5)]);
  }

  @override
  Future<List<HomeInterview>> loadInterviewsOn(DateTime day) async {
    days.add(day);
    if (dayLoader != null) return dayLoader!(day);
    return [
      item(day.day, day: day.day),
      item(90, day: day.day, status: 2),
      item(91, day: day.day, status: 3),
    ];
  }
}

Future<void> mountInterviews(
  WidgetTester tester,
  InterviewTimelineSource source, {
  Size size = const Size(430, 1000),
  double scale = 1,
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
        child: HomeInterviewsPage(
          source: source,
          from: source.now,
          now: () => source.now,
          onOpen: (_) async {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('真实开始时间排序，时长正确，分页去重且失败保留记录', (tester) async {
    final source = InterviewTimelineSource();
    await mountInterviews(tester, source);
    final first = find.byKey(const ValueKey('home-interview-job-1'));
    final second = find.byKey(const ValueKey('home-interview-job-2'));
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
    expect(find.text('45 分钟'), findsNWidgets(2));
    source.failing = true;
    await tester.ensureVisible(find.text('加载更多'));
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
    expect(find.text('连接超时，请检查网络后重试'), findsOneWidget);
    source.failing = false;
    await tester.ensureVisible(find.text('重试'));
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(source.pages, [1, 2, 2]);
    expect(second, findsOneWidget);
    expect(find.byKey(const ValueKey('home-interview-job-3')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('日程包含取消与完成记录，刷新不丢失日期', (tester) async {
    final source = InterviewTimelineSource();
    await mountInterviews(tester, source);
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-04')),
    );
    await tester.pumpAndSettle();
    expect(source.days, [DateTime.utc(2030, 1, 4)]);
    expect(find.byKey(const ValueKey('home-interview-job-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-interview-job-90')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-interview-job-91')), findsOneWidget);
    expect(find.text('已取消'), findsNWidgets(2));
    expect(find.text('已完成'), findsNWidgets(2));
    expect(find.text('加载更多'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(source.days.length, 2);
    expect(source.days.last, DateTime.utc(2030, 1, 4));
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-04')),
    );
    await tester.pumpAndSettle();
    expect(source.pages.last, 1);
    expect(find.byKey(const ValueKey('home-interview-job-1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('切换日期旧响应不覆盖新日期，日历直接在当前页面展开', (tester) async {
    final source = InterviewTimelineSource();
    await mountInterviews(tester, source);
    expect(find.text('面试日程'), findsOneWidget);
    final old = Completer<List<HomeInterview>>();
    source.dayLoader = (day) async => day.day == 4 ? old.future : [];
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-04')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-05')),
    );
    await tester.pumpAndSettle();
    expect(find.text('当日暂无面试安排'), findsOneWidget);
    old.complete([source.item(4, day: 4)]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-interview-job-4')), findsNothing);
    expect(find.text('查看面试日程'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('home-interviews-calendar-toggle')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomeInterviewCalendar), findsOneWidget);
    expect(
      Navigator.of(tester.element(find.byType(HomeInterviewsPage))).canPop(),
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('home-calendar-previous')));
    await tester.pumpAndSettle();
    expect(source.days.last, DateTime.utc(2029, 12, 5));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('按现有状态筛选，过期预约独立归类，刷新和日期切换保留状态', (tester) async {
    final source = InterviewTimelineSource();
    source.dayLoader = (day) async => [
      source.item(1, day: day.day),
      source.item(2, day: day.day, status: 1),
      source.item(3, day: day.day, status: 2),
      source.item(4, day: day.day, status: 3),
      source.item(5, day: day.day, hour: 8),
      source.item(6, day: day.day, hour: 8, status: 1),
    ];
    await mountInterviews(tester, source);
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-03')),
    );
    await tester.pumpAndSettle();
    Future<void> filter(String name) async {
      final target = find.byKey(ValueKey('schedule-filter-$name'));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Finder job(int id) => find.byKey(ValueKey('home-interview-job-$id'));
    await filter('pending');
    expect(job(1), findsOneWidget);
    expect(job(2), findsNothing);
    expect(job(5), findsNothing);
    await filter('confirmed');
    expect(job(2), findsOneWidget);
    expect(job(6), findsNothing);
    await filter('cancelled');
    expect(job(3), findsOneWidget);
    await filter('completed');
    expect(job(4), findsOneWidget);
    await filter('expired');
    expect(job(5), findsOneWidget);
    expect(job(6), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(source.days.last, DateTime.utc(2030, 1, 3));
    expect(job(1), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-04')),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无已失效的面试'), findsOneWidget);
    expect(job(1), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('筛选空结果时仍可翻页，后续匹配记录正常显示', (tester) async {
    final source = InterviewTimelineSource();
    source.scheduleLoader = (page) async => page == 1
        ? HomePageSlice([source.item(1)], nextPage: 2)
        : HomePageSlice([source.item(1), source.item(2, status: 1)]);
    await mountInterviews(tester, source);
    final confirmed = find.byKey(const ValueKey('schedule-filter-confirmed'));
    await tester.ensureVisible(confirmed);
    await tester.tap(confirmed);
    await tester.pumpAndSettle();
    expect(find.text('暂无已确认的面试'), findsOneWidget);
    final more = find.text('继续查找更多日程');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(source.pages, [1, 2]);
    expect(find.byKey(const ValueKey('home-interview-job-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-interview-job-1')), findsNothing);
    expect(find.text('暂无已确认的面试'), findsNothing);
    expect(find.text('加载更多'), findsNothing);
    expect(find.text('已显示全部'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('跨过结束时间后状态筛选自动更新', (tester) async {
    final source = InterviewTimelineSource();
    source.dayLoader = (day) async => [source.item(1, hour: 9)];
    await mountInterviews(tester, source);
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-03')),
    );
    await tester.pumpAndSettle();
    final expired = find.byKey(const ValueKey('schedule-filter-expired'));
    await tester.ensureVisible(expired);
    await tester.tap(expired);
    await tester.pumpAndSettle();
    expect(find.text('暂无已失效的面试'), findsOneWidget);
    source.clock = DateTime.utc(2030, 1, 3, 1, 45);
    await tester.pump(const Duration(minutes: 45));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-interview-job-1')), findsOneWidget);
    expect(find.text('暂无已失效的面试'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('移除日期工具栏后可回到今天，并取消单日筛选恢复完整列表', (tester) async {
    final source = InterviewTimelineSource();
    await mountInterviews(tester, source);
    expect(find.text('全部日期'), findsNothing);
    expect(find.text('日期范围'), findsNothing);
    expect(find.text('1/3'), findsNothing);
    expect(find.text('1/4'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-04')),
    );
    await tester.pumpAndSettle();
    expect(source.days.last, DateTime.utc(2030, 1, 4));
    await tester.tap(find.byKey(const ValueKey('home-calendar-today')));
    await tester.pumpAndSettle();
    expect(source.days.last, DateTime.utc(2030, 1, 3));
    await tester.tap(
      find.byKey(const ValueKey('home-calendar-day-2030-01-03')),
    );
    await tester.pumpAndSettle();
    expect(source.pages.last, 1);
    expect(find.byKey(const ValueKey('home-interview-job-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-interview-job-2')), findsOneWidget);
    expect(find.text('2030年1月3日'), findsOneWidget);
    expect(find.text('2030年1月4日'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(900, 420), 1.0),
  ]) {
    testWidgets('面试时间线在 $size 和字号 $scale 下可操作且不溢出', (tester) async {
      await mountInterviews(
        tester,
        InterviewTimelineSource(),
        size: size,
        scale: scale,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.byKey(const ValueKey('home-interviews-calendar-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeInterviewCalendar), findsOneWidget);
      expect(tester.takeException(), isNull);
      final action = find.byKey(const ValueKey('home-interview-action-1'));
      await tester.scrollUntilVisible(
        action,
        150,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('home-interviews-list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pump();
      expect(find.text('面试开始前5分钟可进入'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
