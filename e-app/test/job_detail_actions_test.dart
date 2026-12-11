import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/job_detail_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';

import 'support/job_detail_fixture.dart';

/// 岗位详情动作区：预览打开求职者视角页面，删除经确认后调用接口并返回列表。
Future<void> pumpDetail(
  WidgetTester tester,
  DetailFakeSource source, {
  Size size = const Size(430, 1000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => TextButton(
              key: const Key('open-detail'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => JobDetailPage(
                    job: {'posId': 1, 'title': 'Java工程师'},
                    source: source,
                  ),
                ),
              ),
              child: const Text('打开岗位'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open-detail')));
  await tester.pumpAndSettle();
}

/// 打开标题栏「岗位操作」菜单，预览与删除入口位于菜单内。
Future<void> openActionMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('job-action-menu')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('预览按钮打开求职者视角预览页，不触发真实投递', (tester) async {
    final source = DetailFakeSource();
    await pumpDetail(tester, source);
    await openActionMenu(tester);
    await tester.tap(find.byKey(const Key('job-preview-entry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('job-preview-banner')), findsOneWidget);
    expect(find.text('求职者视角预览 · 与求职者端岗位详情同源数据'), findsOneWidget);
    expect(find.byKey(const Key('job-preview-title')), findsOneWidget);
    expect(find.text('18K-28K·月薪'), findsOneWidget);
    expect(find.text('杭州 · 3-5年 · 本科'), findsOneWidget);
    expect(find.text('开发接口\n维护服务'), findsOneWidget);
    expect(find.text('• 熟悉Java'), findsOneWidget);
    expect(find.byKey(const Key('job-preview-company-card')), findsOneWidget);
    expect(find.text('测试企业'), findsOneWidget);
    final apply = tester.widget<FilledButton>(
      find.byKey(const Key('job-preview-apply')),
    );
    expect(apply.onPressed, isNull);
    expect(find.textContaining('预览，求职者端可操作'), findsOneWidget);
    expect(source.previewCalls, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('job-preview-banner')), findsNothing);
  });

  testWidgets('删除岗位经确认后调用接口并返回列表，取消不删除', (tester) async {
    final source = DetailFakeSource();
    await pumpDetail(tester, source);
    await openActionMenu(tester);
    await tester.tap(find.byKey(const Key('job-delete-entry')));
    await tester.pumpAndSettle();
    expect(find.textContaining('已有 2 人投递'), findsOneWidget);
    expect(find.textContaining('不可恢复'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(source.deletedJobs, isEmpty);
    expect(find.byType(JobDetailPage), findsOneWidget);

    await openActionMenu(tester);
    await tester.tap(find.byKey(const Key('job-delete-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('job-delete-confirm')));
    await tester.pumpAndSettle();
    expect(source.deletedJobs, [1]);
    expect(find.byType(JobDetailPage), findsNothing);
    expect(find.byKey(const Key('open-detail')), findsOneWidget);
  });

  testWidgets('删除被后端拒绝时留在详情页并提示原因', (tester) async {
    final source = DetailFakeSource()..deleteFailure = true;
    await pumpDetail(tester, source);
    await openActionMenu(tester);
    await tester.tap(find.byKey(const Key('job-delete-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('job-delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.byType(JobDetailPage), findsOneWidget);
    expect(find.textContaining('删除失败'), findsOneWidget);
    expect(source.deletedJobs, isEmpty);
  });

  testWidgets('360dp 手机资料卡统计项保持两列两行', (tester) async {
    final source = DetailFakeSource();
    await pumpDetail(
      tester,
      source,
      size: const Size(360, 900),
      textScale: 1.3,
    );
    final scrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey('job-basic-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('job-basic-published')),
      300,
      scrollable: scrollable,
      maxScrolls: 20,
    );
    await tester.pumpAndSettle();
    final published = tester.getRect(
      find.byKey(const Key('job-basic-published')),
    );
    final applicants = tester.getRect(
      find.byKey(const Key('job-basic-applicants')),
    );
    final views = tester.getRect(find.byKey(const Key('job-basic-views')));
    final interested = tester.getRect(
      find.byKey(const Key('job-basic-interested')),
    );
    expect(applicants.top, closeTo(published.top, 0.5));
    expect(views.top, greaterThan(published.bottom));
    expect(interested.top, closeTo(views.top, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('基础信息资料卡高亮发布日期与投递人数', (tester) async {
    final source = DetailFakeSource();
    await pumpDetail(tester, source);
    expect(find.byKey(const Key('job-basic-published')), findsOneWidget);
    expect(find.text('发布日期：2026-10-16'), findsOneWidget);
    expect(find.byKey(const Key('job-basic-applicants')), findsOneWidget);
    expect(find.text('投递人数：2'), findsOneWidget);
    expect(find.byKey(const Key('job-basic-views')), findsOneWidget);
    expect(find.text('看过：7'), findsOneWidget);
  });
}
