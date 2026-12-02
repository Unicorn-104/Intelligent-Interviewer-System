import 'package:enterprise_recruiter/features/enterprise/dashboard/home_search_page.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/jobs_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'enterprise_home_page_test.dart' show mount;
import 'support/home_fixture.dart';

void main() {
  testWidgets('首页直接输入关键词后进入真实岗位搜索', (tester) async {
    await mount(tester, HomeFixture());
    await tester.enterText(
      find.byKey(const ValueKey('home-search-input')),
      '嵌入式',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(
      tester.widget<JobsPage>(find.byType(JobsPage)).initialKeyword,
      '嵌入式',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('首页搜索复用岗位搜索并传递输入关键词', (tester) async {
    await mount(tester, HomeFixture());
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeSearchPage), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('home-search-query')),
      '产品经理',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(
      tester.widget<JobsPage>(find.byType(JobsPage)).initialKeyword,
      '产品经理',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('320dp 双倍字号首页所有区块不溢出', (tester) async {
    await mount(
      tester,
      HomeFixture(),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
