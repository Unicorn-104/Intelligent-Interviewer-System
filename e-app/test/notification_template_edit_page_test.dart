import 'package:enterprise_recruiter/features/enterprise/notification/notification_template_edit_page.dart';
import 'package:enterprise_recruiter/features/enterprise/notification/template_variables.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpPage(
  WidgetTester tester, {
  Map<String, dynamic>? template,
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
      home: NotificationTemplateEditPage(template: template),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('模板变量在后端占位符与中文标签之间可逆转换', () {
    const raw =
        r'你好 ${candidate_name}，${company_name} 邀请你参加 ${position_name} 面试。';
    const friendly = '你好 【候选人姓名】，【企业名称】 邀请你参加 【岗位名称】 面试。';
    expect(templateToFriendly(raw), friendly);
    expect(friendlyToTemplate(friendly), raw);
    expect(templateSample(raw), '你好 张同学，示例科技 邀请你参加 Flutter 工程师 面试。');
    expect(
      friendlySample('你好【候选人姓名】，面试时间【面试时间】。'),
      '你好张同学，面试时间2026-12-10 10:00。',
    );
    expect(friendlyToTemplate('【未知变量】'), r'${未知变量}');
    expect(templateToFriendly(r'${未知变量}'), '【未知变量】');
    expect(
      commonVariablesForCode('offer_notify').map((item) => item.label),
      containsAll(['薪资范围', '回复截止时间']),
    );
    expect(
      templateSample(r'薪资：${salary_offer}，请在 ${deadline} 前回复。'),
      '薪资：15-20K，请在 2026-12-12 18:00 前回复。',
    );
    expect(commonTemplateVariables, isNotEmpty);
  });

  testWidgets('编辑页用中文标签展示变量且不再出现占位符', (tester) async {
    await pumpPage(
      tester,
      template: {
        'id': 1,
        'title': r'面试通知：${position_name}',
        'content': r'${candidate_name}，你好！请于 ${interview_time} 参加面试。',
        'channel': 1,
        'status': 1,
      },
    );

    expect(find.text('编辑通知模板'), findsOneWidget);
    final title = tester.widget<TextField>(
      find.byKey(const Key('template-title')),
    );
    final content = tester.widget<TextField>(
      find.byKey(const Key('template-content')),
    );
    expect(title.controller!.text, '面试通知：【岗位名称】');
    expect(content.controller!.text, contains('【候选人姓名】'));
    expect(content.controller!.text, contains('【面试时间】'));
    expect(find.textContaining(r'${'), findsNothing);
  });

  testWidgets('点击变量标签插入正文并实时显示示例效果', (tester) async {
    await pumpPage(
      tester,
      template: {
        'id': 1,
        'title': r'面试通知：${position_name}',
        'content': '你好，请参加面试。',
        'channel': 1,
        'status': 1,
      },
    );

    final chip = find
        .byKey(const Key('template-variable-candidate_name'))
        .first;
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    final content = tester.widget<TextField>(
      find.byKey(const Key('template-content')),
    );
    expect(content.controller!.text, endsWith('【候选人姓名】'));
    expect(find.textContaining('Flutter 工程师'), findsWidgets);
    expect(find.textContaining('张同学'), findsWidgets);
  });

  testWidgets('空标题和空正文阻止保存并提示', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('template-save')));
    await tester.pumpAndSettle();

    expect(find.text('请填写模板标题'), findsOneWidget);
    expect(find.text('请填写通知正文'), findsOneWidget);
  });

  testWidgets('窄屏双倍字号下编辑页不溢出', (tester) async {
    await pumpPage(
      tester,
      size: const Size(320, 760),
      textScale: 2,
      template: {
        'id': 1,
        'title': r'面试提醒：${position_name}',
        'content': r'${candidate_name}，距离面试还有 ${reminder_lead_minutes} 分钟。',
        'channel': 1,
        'status': 1,
      },
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('template-content')), findsOneWidget);
  });
}
