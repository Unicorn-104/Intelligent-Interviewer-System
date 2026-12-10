import 'package:enterprise_recruiter/features/enterprise/talent/talent_ai_report_page.dart';
import 'package:enterprise_recruiter/features/enterprise/talent/models/talent_detail_view_data.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/talent_detail_fixture.dart';

Future<void> pumpReport(
  WidgetTester tester,
  TalentFakeSource source, {
  TalentJobContext? job = talentTestJob,
}) async {
  tester.view.physicalSize = const Size(480, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: TalentAiReportPage(
        talent: const {'talentId': 11, 'name': '合成候选人'},
        source: source,
        jobContext: job,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('岗位 AI 评分报告展示综合匹配度、雷达与推荐理由', (tester) async {
    final source = TalentFakeSource();
    await pumpReport(tester, source);

    expect(find.text('合成候选人 · AI评分报告'), findsOneWidget);
    expect(find.byKey(const Key('talent-ai-analysis-card')), findsOneWidget);
    expect(find.text('AI分析结果'), findsOneWidget);
    expect(find.text('综合匹配度'), findsOneWidget);
    expect(find.text('91.0'), findsOneWidget);
    expect(find.text('推荐理由'), findsOneWidget);
    expect(find.textContaining('合成推荐理由：具备Dart项目经验'), findsOneWidget);
    expect(source.matchCalls, 1);
    expect(source.reportCalls, 0);
  });

  testWidgets('无岗位上下文时回退历史 AI 推荐报告', (tester) async {
    final source = TalentFakeSource();
    await pumpReport(tester, source, job: null);

    expect(find.text('91.0'), findsOneWidget);
    expect(find.textContaining('合成推荐理由：具备Dart项目经验'), findsOneWidget);
    expect(source.matchCalls, 0);
    expect(source.reportCalls, 1);
  });

  testWidgets('无必备技能时不展示服务返回的零分，无报告显示空态', (tester) async {
    final source = TalentFakeSource()
      ..report = null
      ..match = const TalentMatchData(
        requiredSkills: [],
        result: {'skillMatch': 0},
      );
    await pumpReport(tester, source);

    expect(find.text('尚未分析，请在求职者列表点击AI辅助筛选'), findsOneWidget);
    expect(find.text('技能重合度：0%'), findsNothing);
    expect(find.text('暂无推荐理由'), findsOneWidget);
  });

  testWidgets('岗位分析失败可单独重试，不重复读取候选人详情', (tester) async {
    final source = TalentFakeSource()..matchFails = true;
    await pumpReport(tester, source);

    expect(find.text('88 分'), findsNothing);
    final retry = find.text('重试').first;
    expect(retry, findsOneWidget);
    source.matchFails = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(source.matchCalls, 2);
    expect(source.detailCalls, 1);
    expect(find.text('91.0'), findsOneWidget);
    expect(find.text('未提供相关材料的维度按0分计入综合分'), findsOneWidget);
  });
}
