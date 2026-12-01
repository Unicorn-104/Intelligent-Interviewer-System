import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_exception.dart';
import 'package:intelligent_interviewer/features/auth/domain/auth_session.dart';
import 'package:intelligent_interviewer/models/job.dart';
import 'package:intelligent_interviewer/screens/job_detail_screen.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';
import 'package:intelligent_interviewer/widgets/job_card.dart';

import 'company_test_support.dart' show session;
import 'job_favorites_test_support.dart';

Job get job => Job.fromJson({
  'positionId': 91,
  'title': '高级Java开发工程师',
  'company': '杭州云智科技有限公司',
  'city': '杭州',
  'salaryMin': 22000,
  'salaryMax': 38000,
  'experience': '5-10年',
  'education': 3,
  'matchScore': 90,
  'tags': ['分布式系统', 'Redis', 'MySQL', 'Spring Boot'],
  'applied': true,
});

Widget app(
  FakeJobFavoriteApi api, {
  AuthSession auth = session,
  VoidCallback? onLogin,
  Future<bool> Function(Job)? onApply,
  double textScale = 1,
}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(
    body: Align(
      alignment: Alignment.topCenter,
      child: JobCard(
        job: job,
        session: auth,
        homeStyle: true,
        favoriteApi: api,
        onLoginRequired: onLogin,
        onApply: onApply,
      ),
    ),
  ),
);

void main() {
  testWidgets('首次查询在后台完成，不显示转圈，普通岗位重建不重复查询', (tester) async {
    var reads = 0;
    final pending = Completer<bool>();
    final api = FakeJobFavoriteApi()
      ..onState = () {
        reads++;
        return pending.future;
      };
    addTearDown(api.client.close);
    await tester.pumpWidget(app(api));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.star_border_rounded), findsOneWidget);
    expect(find.byTooltip('正在加载收藏状态'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏职位'), findsOneWidget);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(find.byTooltip('取消收藏职位'), findsOneWidget);
  });

  testWidgets(
    'home star saves and refreshes after cancellation in job details',
    (tester) async {
      tester.view.physicalSize = const Size(375, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FakeJobFavoriteApi();
      addTearDown(api.client.close);
      var applications = 0;
      await tester.pumpWidget(
        app(
          api,
          onApply: (_) async {
            applications++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('投递'), findsNothing);
      expect(find.text('已投递'), findsNothing);
      expect(tester.getSize(find.byType(JobCard)).height, lessThan(130));
      await tester.tap(find.byTooltip('收藏职位'));
      await tester.pumpAndSettle();
      expect(api.saves, [(91, true)]);
      expect(find.byType(JobDetailScreen), findsNothing);
      expect(find.byTooltip('取消收藏职位'), findsOneWidget);

      await tester.tap(find.text(job.title));
      await tester.pumpAndSettle();
      expect(find.byType(JobDetailScreen), findsOneWidget);
      expect(
        tester.widget<JobDetailScreen>(find.byType(JobDetailScreen)).onApply,
        isNotNull,
      );
      await tester.tap(find.byTooltip('取消收藏职位'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.saves, [(91, true), (91, false)]);
      expect(find.byTooltip('收藏职位'), findsOneWidget);
      expect(applications, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('home favorite retries errors and blocks duplicate saves', (
    tester,
  ) async {
    final api = FakeJobFavoriteApi()
      ..onState = () async => throw const ApiException('请重试');
    addTearDown(api.client.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    expect(find.byTooltip('重试加载收藏状态'), findsOneWidget);
    api.onState = null;
    await tester.tap(find.byTooltip('重试加载收藏状态'));
    await tester.pumpAndSettle();
    api.onSave = (_, _) async => throw const ApiException('暂时无法收藏，请重试');
    await tester.tap(find.byTooltip('收藏职位'));
    await tester.pumpAndSettle();
    expect(find.text('暂时无法收藏，请重试'), findsOneWidget);
    expect(find.byTooltip('取消收藏职位'), findsNothing);

    final saved = Completer<bool>();
    api.saves.clear();
    api.onSave = (_, _) => saved.future;
    await tester.tap(find.byTooltip('收藏职位'));
    await tester.pump();
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('收藏职位'));
    expect(api.saves, [(91, true)]);
    saved.complete(true);
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏职位'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact home card fits narrow screens with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FakeJobFavoriteApi();
    addTearDown(api.client.close);
    await tester.pumpWidget(app(api, textScale: 1.4));
    await tester.pumpAndSettle();
    expect(find.text('AI 匹配 90% · 仅供参考'), findsOneWidget);
    expect(find.byTooltip('收藏职位'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'guest favorite requests login without reading or writing private state',
    (tester) async {
      var reads = 0, logins = 0;
      final api = FakeJobFavoriteApi()
        ..onState = () async {
          reads++;
          return false;
        };
      addTearDown(api.client.close);
      const guest = AuthSession(
        token: '',
        userId: 0,
        userName: 'guest',
        nickName: '游客',
      );
      await tester.pumpWidget(app(api, auth: guest, onLogin: () => logins++));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('收藏职位'));
      await tester.pumpAndSettle();
      expect(logins, 1);
      expect(reads, 0);
      expect(api.saves, isEmpty);
    },
  );
}
