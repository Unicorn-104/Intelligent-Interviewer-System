import 'dart:async';

import 'package:enterprise_recruiter/features/enterprise/dashboard/home_page.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_lists_page.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_models.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_section.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_interview_section.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_interview_preview.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_applications_section.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/job_detail_page.dart';
import 'package:enterprise_recruiter/features/enterprise/talent/talent_detail_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/home_fixture.dart';

Future<void> mount(
  WidgetTester tester,
  HomeFixture source, {
  Size size = const Size(420, 900),
  double textScale = 1,
  VoidCallback? onJobs,
  Future<void> Function(HomeInterview)? onStartInterview,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  FlutterSecureStorage.setMockInitialValues({});
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        ),
        child: HomePage(
          dataSource: source,
          onNotifications: () {},
          onFeatures: () {},
          onInterviews: () {},
          onJobs: onJobs ?? () {},
          onStartInterview: onStartInterview,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Finder inHome(Finder matching) =>
    find.descendant(of: find.byType(HomePage), matching: matching);

Future<void> more(WidgetTester tester, String title) async {
  await tester.pumpAndSettle();
  final section = inHome(find.widgetWithText(HomeSection, title));
  final button = find.descendant(of: section, matching: find.text('更多'));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(900, 420),
    const Size(420, 900),
  ]) {
    testWidgets('真实首页在 $size 和安全区内显示当日面试及三条岗位且不溢出', (tester) async {
      await mount(tester, HomeFixture(), size: size);
      expect(find.text('示例企业'), findsNothing);
      expect(
        find.byKey(const ValueKey('home-header-background')),
        findsOneWidget,
      );
      expect(inHome(find.byType(HomeInterviewPreview)), findsNWidgets(4));
      expect(inHome(find.byType(HomeApplicationRow)), findsNWidgets(3));
      final applications = inHome(find.widgetWithText(HomeSection, '岗位投递概览'));
      expect(
        find.descendant(of: applications, matching: find.byType(Card)),
        findsNWidgets(3),
      );
      for (final row in tester.widgetList<HomeApplicationRow>(
        inHome(find.byType(HomeApplicationRow)),
      )) {
        expect(row.companyName, '示例企业');
      }
      for (final title in ['近期面试', '今日概览']) {
        expect(
          tester
              .widget<HomeSection>(
                inHome(find.widgetWithText(HomeSection, title)),
              )
              .wrapInCard,
          title == '近期面试' ? isTrue : isFalse,
        );
      }
      final badge = tester.widget<Badge>(
        find.byKey(const ValueKey('home-notice-badge')),
      );
      expect(badge.isLabelVisible, isTrue);
      expect(find.byKey(const ValueKey('home-stat-待终审')), findsNothing);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('home-today-application')))
            .data,
        '0',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('面试更多保留原列表，岗位投递更多调用岗位 Tab 入口', (tester) async {
    var jobsOpened = 0;
    await mount(tester, HomeFixture(), onJobs: () => jobsOpened++);
    await more(tester, '近期面试');
    expect(find.byType(HomeInterviewsPage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(HomeInterviewsPage),
        matching: find.byType(HomeInterviewRow),
      ),
      findsWidgets,
    );
    final fourth = find.descendant(
      of: find.byType(HomeInterviewsPage),
      matching: find.byKey(const ValueKey('home-interview-4')),
    );
    await tester.scrollUntilVisible(
      fourth,
      240,
      scrollable: find
          .descendant(
            of: find.byType(HomeInterviewsPage),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    expect(fourth, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(inHome(find.byType(HomeInterviewPreview)), findsNWidgets(4));
    await more(tester, '岗位投递概览');
    expect(jobsOpened, 1);
    expect(find.byType(HomeApplicationsPage), findsNothing);
    expect(
      Navigator.of(tester.element(find.byType(HomePage))).canPop(),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('区块失败不遮住其他数据，重试成功后恢复列表', (tester) async {
    final source = HomeFixture()..failures.add('interviews');
    await mount(tester, source);
    expect(inHome(find.byType(HomeApplicationRow)), findsNWidgets(3));
    expect(find.text('连接超时，请检查网络后重试'), findsOneWidget);
    source.failures.clear();
    final retry = inHome(find.text('重试'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    expect(inHome(find.byType(HomeInterviewPreview)), findsNWidgets(4));
    expect(source.calendarCalls, 2);
  });

  testWidgets('空态不造假，加载态保留可见骨架', (tester) async {
    final source = HomeFixture()
      ..empty = true
      ..unread = 0;
    await mount(tester, source);
    expect(find.text('当日暂无面试安排'), findsOneWidget);
    expect(find.text('切换上方日期，查看其他面试日程'), findsNothing);
    expect(find.text('暂无岗位投递数据'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-briefs-viewport')), findsOneWidget);
    expect(find.text('暂无新的招聘动态'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-brief-empty-art')), findsOneWidget);
    expect(find.text('今天暂无新的招聘动态'), findsNothing);
    expect(
      tester
          .widget<Badge>(find.byKey(const ValueKey('home-notice-badge')))
          .isLabelVisible,
      isFalse,
    );
    final pending = HomeFixture()
      ..pendingInterviews = Completer<HomePageSlice<HomeInterview>>();
    await tester.pumpWidget(const SizedBox.shrink());
    await mount(tester, pending);
    expect(find.byType(HomeSkeleton), findsOneWidget);
    expect(find.text('正在加载…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('默认详情仍是 Tab 0，首页投递入口显式打开 Tab 1', (tester) async {
    expect(const JobDetailPage(job: {}).initialTab, 0);
    await mount(tester, HomeFixture());
    final row = inHome(find.byKey(const ValueKey('home-job-1')));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    final detail = tester.widget<JobDetailPage>(find.byType(JobDetailPage));
    expect(detail.initialTab, 1);
    final tabs = tester.widget<TabBar>(
      find.descendant(
        of: find.byType(JobDetailPage),
        matching: find.byType(TabBar),
      ),
    );
    expect(tabs.controller!.index, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
  for (final fromMore in [false, true]) {
    testWidgets('${fromMore ? '更多列表' : '首页日历'}点击面试资料卡进入对应岗位基础信息', (
      tester,
    ) async {
      final source = HomeFixture();
      await mount(tester, source);
      if (fromMore) await more(tester, '近期面试');
      final card = find.byKey(const ValueKey('home-interview-job-1'));
      final title = find.descendant(of: card, matching: find.text('示例面试岗位 1'));
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pumpAndSettle();
      final page = find.byType(JobDetailPage);
      final detail = tester.widget<JobDetailPage>(page);
      expect(detail.job['posId'], 100);
      expect(detail.job['title'], '示例面试岗位 1');
      expect(detail.initialTab, 0);
      final tabs = tester.widget<TabBar>(
        find.descendant(of: page, matching: find.byType(TabBar)),
      );
      expect(tabs.controller!.index, 0);
      final calls = source.calendarCalls;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(JobDetailPage), findsNothing);
      expect(source.calendarCalls, calls + 1);
      expect(
        find.byType(HomeInterviewsPage),
        fromMore ? findsOneWidget : findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }
  for (final sample in <(int?, bool)>[
    (100, false),
    (null, false),
    (100, true),
    (null, true),
  ]) {
    final (position, fromMore) = sample;
    testWidgets(
      '${fromMore ? '更多列表' : '首页'}头像进入候选人详情，岗位上下文 $position，返回保留原页面',
      (tester) async {
        final source = HomeFixture();
        final interview = HomeInterview(
          raw: {
            'appointmentId': 31,
            'candidateId': 207,
            'positionId': position,
            'candidateName': '合成求职者',
            'positionTitle': '合成岗位',
            'startTime': '2030-01-02 10:00',
            'status': 0,
          },
          startTime: DateTime.utc(2030, 1, 2, 2),
          status: 0,
        );
        source.pendingInterviews = Completer<HomePageSlice<HomeInterview>>()
          ..complete(HomePageSlice([interview]));
        var started = 0;
        await mount(tester, source, onStartInterview: (_) async => started++);
        if (fromMore) await more(tester, '近期面试');
        final avatar = find.byKey(
          const ValueKey('home-interview-candidate-31'),
        );
        await tester.ensureVisible(avatar);
        await tester.pumpAndSettle();
        await tester.tap(avatar);
        await tester.pumpAndSettle();
        final page = find.byType(TalentDetailPage);
        final detail = tester.widget<TalentDetailPage>(page);
        expect(detail.talent['talentId'], 207);
        expect(detail.talent['name'], '合成求职者');
        expect(detail.jobContext?.positionId, position);
        if (position != null) expect(detail.jobContext!.title, '合成岗位');
        expect(find.byType(JobDetailPage), findsNothing);
        expect(started, 0);
        final calls = source.calendarCalls;
        final interviewCalls = source.interviewCalls;
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(TalentDetailPage), findsNothing);
        expect(source.calendarCalls, calls + 1);
        expect(
          find.byType(HomeInterviewsPage),
          fromMore ? findsOneWidget : findsNothing,
        );
        if (fromMore) {
          expect(source.interviewCalls, interviewCalls + 2);
          expect(
            find.byKey(const ValueKey('home-interview-candidate-31')),
            findsOneWidget,
          );
        } else {
          expect(find.text('2030-01-02'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      },
    );
  }

  testWidgets('缺失候选人ID的头像不打开错误详情，也不误触岗位卡片', (tester) async {
    final source = HomeFixture();
    source.pendingInterviews = Completer<HomePageSlice<HomeInterview>>()
      ..complete(
        HomePageSlice([
          HomeInterview(
            raw: {
              'appointmentId': 32,
              'positionId': 100,
              'candidateName': '合成求职者',
            },
            startTime: DateTime.utc(2030, 1, 2, 2),
            status: 0,
          ),
        ]),
      );
    await mount(tester, source);
    final avatar = find.byKey(const ValueKey('home-interview-candidate-32'));
    await tester.ensureVisible(avatar);
    await tester.pumpAndSettle();
    await tester.tap(avatar);
    await tester.pumpAndSettle();
    expect(find.byType(TalentDetailPage), findsNothing);
    expect(find.byType(JobDetailPage), findsNothing);
    expect(
      Navigator.of(tester.element(find.byType(HomePage))).canPop(),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('更多列表缺失候选人ID时头像不误跳岗位或详情', (tester) async {
    final source = HomeFixture();
    source.pendingInterviews = Completer<HomePageSlice<HomeInterview>>()
      ..complete(
        HomePageSlice([
          HomeInterview(
            raw: {
              'appointmentId': 33,
              'positionId': 100,
              'candidateName': '合成求职者',
            },
            startTime: DateTime.utc(2030, 1, 2, 2),
            status: 0,
          ),
        ]),
      );
    await mount(tester, source);
    await more(tester, '近期面试');
    final avatar = find.byKey(const ValueKey('home-interview-candidate-33'));
    await tester.ensureVisible(avatar);
    await tester.pumpAndSettle();
    final calls = source.interviewCalls;
    await tester.tap(avatar);
    await tester.pumpAndSettle();
    expect(find.byType(TalentDetailPage), findsNothing);
    expect(find.byType(JobDetailPage), findsNothing);
    expect(find.byType(HomeInterviewsPage), findsOneWidget);
    expect(source.interviewCalls, calls);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
