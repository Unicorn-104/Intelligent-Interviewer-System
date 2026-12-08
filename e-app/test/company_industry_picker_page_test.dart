import 'package:enterprise_recruiter/features/enterprise/profile/company_industry_picker_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/company_industries.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpPicker(
  WidgetTester tester, {
  String initial = '',
  Future<String?> Function(String industry)? onSubmit,
  Size size = const Size(430, 900),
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
      home: CompanyIndustryPickerPage(
        initialIndustry: initial,
        onSubmit: onSubmit ?? (_) async => null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('行业目录覆盖 23 个一级分类且二级名称唯一', () {
    expect(companyIndustryGroups.length, 23);
    expect(companyIndustryGroups.first.name, '互联网/AI');
    expect(companyIndustryGroups.last.name, '金融');
    final names = allCompanyIndustries.toList();
    expect(names.length, greaterThan(150));
    expect(names.toSet().length, names.length);
    expect(normalizeCompanyIndustry('互联网/软件服务'), '软件服务');
    expect(normalizeCompanyIndustry('视觉设计'), '视觉设计');
    expect(normalizeCompanyIndustry(''), isNull);
    expect(
      searchCompanyIndustries('品牌').map((item) => item.industry),
      containsAll(['品牌设计', '品牌公关']),
    );
  });

  testWidgets('未选择行业时完成按钮不可用', (tester) async {
    await pumpPicker(tester);
    final done = tester.widget<TextButton>(
      find.byKey(const Key('company-industry-done')),
    );
    expect(done.onPressed, isNull);
  });

  testWidgets('行业搜索进入不自动聚焦，点击输入框才聚焦且点击外部收起', (tester) async {
    await pumpPicker(tester);
    final input = find.byKey(const Key('company-industry-search'));
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(input);
    await tester.pump();
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tapAt(const Offset(420, 700));
    await tester.pump();
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('兼容旧行业值预选，切换一级分类后单选并保存', (tester) async {
    String? saved;
    await pumpPicker(
      tester,
      initial: '互联网/软件服务',
      onSubmit: (industry) async {
        saved = industry;
        return null;
      },
    );

    expect(find.text('设置所属行业'), findsOneWidget);
    expect(
      find.byKey(const Key('company-industry-option-软件服务')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('company-industry-selected-check')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('company-industry-group-设计')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-option-视觉设计')));
    await tester.pumpAndSettle();
    expect(find.text('视觉设计'), findsOneWidget);
    expect(
      find.byKey(const Key('company-industry-selected-check')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('company-industry-done')));
    await tester.pumpAndSettle();
    expect(saved, '视觉设计');
    expect(find.text('设置所属行业'), findsNothing);
  });

  testWidgets('搜索可按一级分类或二级行业命中并选择', (tester) async {
    String? saved;
    await pumpPicker(
      tester,
      onSubmit: (industry) async {
        saved = industry;
        return null;
      },
    );

    await tester.enterText(
      find.byKey(const Key('company-industry-search')),
      '品牌',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('company-industry-search-results')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('company-industry-search-option-品牌设计')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('company-industry-search-option-品牌公关')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const Key('company-industry-search-option-品牌设计')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-done')));
    await tester.pumpAndSettle();
    expect(saved, '品牌设计');
  });

  testWidgets('保存失败保留当前选择和页面', (tester) async {
    await pumpPicker(tester, initial: '互联网', onSubmit: (_) async => '行业保存失败');

    await tester.tap(find.byKey(const Key('company-industry-group-产品')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-option-企业软件')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-done')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('company-industry-error')), findsOneWidget);
    expect(find.text('行业保存失败'), findsOneWidget);
    expect(find.text('设置所属行业'), findsOneWidget);
    expect(
      find.byKey(const Key('company-industry-option-企业软件')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('company-industry-selected-check')),
      findsOneWidget,
    );
  });

  testWidgets('320dp 双倍字号下可搜索并完成选择', (tester) async {
    String? saved;
    await pumpPicker(
      tester,
      size: const Size(320, 740),
      textScale: 2,
      onSubmit: (industry) async {
        saved = industry;
        return null;
      },
    );
    expect(tester.takeException(), isNull);

    await tester.enterText(
      find.byKey(const Key('company-industry-search')),
      '品牌',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const Key('company-industry-search-option-品牌设计')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-done')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(saved, '品牌设计');
  });
}
