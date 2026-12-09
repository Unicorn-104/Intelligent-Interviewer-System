import 'package:enterprise_recruiter/features/enterprise/dashboard/home_search_page.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_header.dart';
import 'package:enterprise_recruiter/features/enterprise/enterprise_shell.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/jobs_page.dart';
import 'package:enterprise_recruiter/features/enterprise/talent/data/talent_pool_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/talent/talent_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'job_publish_page_test.dart' as publish;
import 'support/jobs_fixture.dart';

EditableText input(WidgetTester tester, Finder field) =>
    tester.widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );

void main() {
  testWidgets('进入首页搜索页不自动聚焦，点击输入框才聚焦，点击空白收起', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HomeSearchPage(onInterviews: () {}),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('home-search-query'));
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(field, kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isTrue);
    await tester.tapAt(const Offset(200, 500), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('手机触摸首页搜索框外部取消焦点，保留输入且不触发搜索', (tester) async {
    final searches = <String>[];
    var outsideTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              HomeSearchBar(onSearch: searches.add),
              Expanded(
                child: GestureDetector(
                  key: const Key('outside'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => outsideTaps++,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final field = find.byKey(const ValueKey('home-search-input'));
    await tester.enterText(field, '  产品经理  ');
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isTrue);
    await tester.tap(
      find.byKey(const Key('outside')),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(input(tester, field).controller.text, '  产品经理  ');
    expect(outsideTaps, 1);
    expect(searches, isEmpty);
    await tester.tap(field, kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isTrue);
  });

  for (final keyboard in [false, true]) {
    testWidgets('首页通过${keyboard ? '键盘' : '按钮'}搜索后返回不会恢复输入焦点', (tester) async {
      final searches = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: HomeSearchBar(
                onSearch: (query) {
                  searches.add(query);
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          Scaffold(appBar: AppBar(title: const Text('搜索结果'))),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('home-search-input'));
      await tester.enterText(field, '  Flutter  ');
      await tester.pumpAndSettle();
      if (keyboard) {
        await tester.testTextInput.receiveAction(TextInputAction.search);
      } else {
        await tester.tap(find.text('搜索'), kind: PointerDeviceKind.touch);
      }
      await tester.pumpAndSettle();
      expect(searches, ['Flutter']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(input(tester, field).focusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(input(tester, field).controller.text, '  Flutter  ');
    });
  }

  testWidgets('切换Tab再回来不会恢复首页搜索焦点', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: EnterpriseModuleShell(
          onLogout: () {},
          loadMessageUnread: () async => 0,
          pollMessageUnread: false,
          tabBuilders: [
            (_) => Scaffold(body: HomeSearchBar(onSearch: (_) {})),
            (_) => const Scaffold(body: Text('岗位根页面')),
            (_) => const Scaffold(body: Text('消息根页面')),
            (_) => const Scaffold(body: Text('我的根页面')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('home-search-input'));
    await tester.enterText(field, '保留关键词');
    await tester.pumpAndSettle();
    await tester.tap(find.text('岗位'), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    await tester.tap(find.text('首页'), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(input(tester, field).controller.text, '保留关键词');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('岗位搜索触摸标题取消焦点且不改变查询和关键词', (tester) async {
    final source = JobsFixture();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobsPage(loadJobs: source.load),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jobs-search'));
    await tester.enterText(field, '保留岗位关键词');
    await tester.pumpAndSettle();
    final calls = source.calls.length;
    await tester.tap(find.text('岗位'), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(input(tester, field).controller.text, '保留岗位关键词');
    expect(source.calls.length, calls);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('人才搜索触摸外部取消焦点，重新聚焦后仍可搜索', (tester) async {
    final keywords = <String?>[];
    final source = TalentPoolDataSource(
      loader:
          ({
            String? keyword,
            String? tag,
            required int pageNum,
            required int pageSize,
          }) async {
            keywords.add(keyword);
            return [];
          },
      optionsLoader: () async => {'directions': [], 'tags': []},
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TalentPage(source: source),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('talent-search'));
    await tester.enterText(field, '合成候选人');
    await tester.pumpAndSettle();
    final calls = keywords.length;
    await tester.tapAt(const Offset(2, 2), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(keywords.length, calls);
    expect(input(tester, field).controller.text, '合成候选人');
    await tester.tap(field, kind: PointerDeviceKind.touch);
    await tester.pump();
    await tester.tap(
      find.byKey(const Key('talent-search-submit')),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    expect(keywords.last, '合成候选人');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('部门弹层搜索外部取消焦点，选项点击继续生效', (tester) async {
    await publish.openPage(tester);
    await tester.tap(find.byKey(const Key('job-department')));
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == '搜索部门名称',
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, '产品');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('job-dept-option-产品研发部')),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
    expect(input(tester, field).focusNode.hasFocus, isFalse);
    await tester.tap(find.byKey(const Key('job-dept-confirm')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('job-department')))
          .controller!
          .text,
      '产品研发部',
    );
  });
}
