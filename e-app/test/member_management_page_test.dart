import 'dart:async';

import 'package:enterprise_recruiter/features/enterprise/profile/member_management_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/member_role_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/member_management_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/member_management_sheets.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/member_management_visuals.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/member_management_fixture.dart';

Future<void> mountMembers(
  WidgetTester tester,
  FakeMemberSource source, {
  Size size = const Size(411, 1000),
  double scale = 1,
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
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: MemberManagementPage(source: source),
    ),
  );
  await tester.pumpAndSettle();
}

Finder card(int id) => find.byKey(ValueKey('enterprise-member-$id'));
Finder status(int id) => find.byKey(ValueKey('enterprise-member-status-$id'));
Future<void> memberSearch(WidgetTester tester, String query) async {
  await tester.enterText(find.byKey(const Key('member-search')), query);
  await tester.pumpAndSettle();
}

Future<void> filterSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('member-filter')));
  await tester.pumpAndSettle();
}

Future<void> apply(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('member-filter-apply')));
  await tester.pumpAndSettle();
}

Future<void> openRolePage(WidgetTester tester, int id) async {
  await tester.scrollUntilVisible(
    find.byKey(ValueKey('enterprise-member-more-$id')),
    160,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('enterprise-member-more-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('enterprise-member-role-$id')));
  await tester.pumpAndSettle();
}

Future<void> inviteSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('enterprise-management-invite')));
  await tester.pumpAndSettle();
}

void main() {
  test('本地组合筛选兼容真实角色、账号和布尔/数字状态', () {
    final members = memberFixtures();
    expect(
      filterMembers(members, 'HR.B', (
        roleId: 102,
        department: '人力资源部',
        enabled: false,
      )).single['userId'],
      5,
    );
    expect(filterMembers(members, '李文', allMemberFilters).single['userId'], 3);
    expect(
      filterMembers(members, '', (
        roleId: null,
        department: '未分配',
        enabled: false,
      )).single['userId'],
      6,
    );
    expect(members.where(memberEnabled).length, 4);
  });
  test('晚到的刷新不会覆盖成功修改后的状态', () async {
    final source = FakeMemberSource();
    final controller = MemberManagementController(source);
    await controller.refresh();
    final old = source.rows
        .map((member) => Map<String, dynamic>.from(member))
        .toList();
    final gate = Completer<List<Map<String, dynamic>>>();
    source.loadGates.add(gate);
    final stale = controller.refresh();
    await controller.changeStatus(2, false);
    gate.complete(old);
    await stale;
    expect(
      memberEnabled(
        controller.members.firstWhere((member) => member['userId'] == 2),
      ),
      false,
    );
    controller.dispose();
  });
  testWidgets('真实人数统计、原字段、角色标签和操作入口', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    final summary = find.byType(MemberOverview);
    for (final value in ['6', '4', '2', '成员总数', '启用成员', '停用成员']) {
      expect(
        find.descendant(of: summary, matching: find.text(value)),
        findsOneWidget,
      );
    }
    expect(find.text('添加成员'), findsOneWidget);
    expect(find.text('账号：synthetic.admin'), findsOneWidget);
    expect(find.text('招聘经理'), findsOneWidget);
    expect(find.text('管理员'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('姓名和账号搜索，触摸外部释放焦点', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    await memberSearch(tester, 'HR.A');
    expect(card(2), findsOneWidget);
    expect(card(1), findsNothing);
    await tester.tap(find.text('成员总数'));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      false,
    );
    await memberSearch(tester, '李文轩');
    expect(card(3), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(card(1), findsOneWidget);
  });
  testWidgets('搜索框下移除快捷筛选，漏斗打开分类筛选', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    for (final key in [
      'member-filter-all',
      'member-filter-role',
      'member-filter-department',
      'member-filter-status',
    ]) {
      expect(find.byKey(ValueKey(key)), findsNothing);
    }
    await filterSheet(tester);
    expect(find.text('筛选成员'), findsOneWidget);
    for (var index = 0; index < 3; index++) {
      expect(
        find.byKey(ValueKey('member-filter-category-$index')),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(const ValueKey('member-filter-category-2')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('角色部门状态联合筛选、取消草稿、清除和查询结果数', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await filterSheet(tester);
    await tester.tap(find.byKey(const ValueKey('member-role-filter-102')));
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(card(1), findsOneWidget);
    await filterSheet(tester);
    await tester.tap(find.byKey(const ValueKey('member-role-filter-102')));
    await tester.tap(
      find.byKey(const ValueKey('member-department-filter-人力资源部')),
    );
    await tester.tap(find.byKey(const ValueKey('member-status-filter-false')));
    await apply(tester);
    expect(card(5), findsOneWidget);
    expect(card(2), findsNothing);
    expect(find.text('当前 1 人 · 共 6 人'), findsOneWidget);
    expect(source.loads, 1);
    await filterSheet(tester);
    await tester.tap(find.byKey(const Key('member-filter-clear')));
    await apply(tester);
    expect(card(1), findsOneWidget);
  });
  testWidgets('漏斗筛选选择角色、部门和全部恢复', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    await filterSheet(tester);
    await tester.tap(find.byKey(const ValueKey('member-role-filter-103')));
    await apply(tester);
    expect(card(3), findsOneWidget);
    expect(card(1), findsNothing);
    await filterSheet(tester);
    await tester.tap(
      find.byKey(const ValueKey('member-department-filter-产品研发部')),
    );
    await apply(tester);
    expect(card(3), findsOneWidget);
    expect(card(2), findsNothing);
    await filterSheet(tester);
    await tester.tap(find.byKey(const Key('member-filter-clear')));
    await apply(tester);
    expect(card(1), findsOneWidget);
    expect(card(2), findsOneWidget);
  });
  testWidgets('启停成功同步计数并保留搜索，失败不改变真实状态', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await memberSearch(tester, 'synthetic.hr.b');
    await tester.tap(status(5));
    await tester.pumpAndSettle();
    expect(source.statuses, [(5, true)]);
    expect(tester.widget<Switch>(status(5)).value, true);
    expect(find.text('synthetic.hr.b'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MemberOverview),
        matching: find.text('5'),
      ),
      findsOneWidget,
    );
    source.statusFails = true;
    await tester.tap(status(5));
    await tester.pumpAndSettle();
    expect(find.text('状态保存失败'), findsOneWidget);
    expect(tester.widget<Switch>(status(5)).value, true);
  });
  testWidgets('保存中阻止同一成员重复提交，其他成员不被锁住', (tester) async {
    final source = FakeMemberSource()..statusGate = Completer<void>();
    await mountMembers(tester, source);
    await tester.tap(status(1));
    await tester.pump();
    await tester.tap(status(1));
    await tester.pump();
    expect(source.statuses.length, 1);
    expect(tester.widget<Switch>(status(1)).onChanged, isNull);
    expect(tester.widget<Switch>(status(2)).onChanged, isNotNull);
    source.statusGate!.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(status(1)).value, false);
  });
  testWidgets('角色管理失败保留选择，可重试并刷新标签', (tester) async {
    final source = FakeMemberSource()..roleFails = true;
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await tester.tap(find.byKey(const ValueKey('member-role-option-103')));
    await tester.tap(find.byKey(const Key('member-role-save')));
    await tester.pumpAndSettle();
    expect(find.text('角色保存失败'), findsOneWidget);
    expect(find.byType(MemberRolePage), findsOneWidget);
    source.roleFails = false;
    await tester.tap(find.byKey(const Key('member-role-save')));
    await tester.pumpAndSettle();
    expect(find.byType(MemberRolePage), findsNothing);
    expect(
      find.descendant(of: card(2), matching: find.text('面试官')),
      findsOneWidget,
    );
    expect(source.roles, [(2, 103), (2, 103)]);
  });
  testWidgets('角色页完成位于右上，未改或返回均不写接口', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await openRolePage(tester, 1);
    expect(find.byType(MemberRolePage), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byKey(const Key('member-role-save')),
        matching: find.byType(AppBar),
      ),
      findsOneWidget,
    );
    expect(find.text('完成'), findsOneWidget);
    expect(find.text('取消'), findsNothing);
    expect(find.text('确定'), findsNothing);
    await tester.tap(find.byKey(const Key('member-role-save')));
    await tester.pumpAndSettle();
    expect(source.roles, isEmpty);
    await openRolePage(tester, 1);
    await tester.tap(find.byKey(const ValueKey('member-role-option-102')));
    expect(source.roles, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(source.roles, isEmpty);
    expect(
      find.descendant(of: card(1), matching: find.text('管理员')),
      findsOneWidget,
    );
  });
  testWidgets('角色页系统返回丢弃草稿，再进入恢复原角色', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await tester.tap(find.byKey(const ValueKey('member-role-option-103')));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(source.roles, isEmpty);
    await openRolePage(tester, 2);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('member-role-option-102')),
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
  });
  testWidgets('完成保存中防重复并阻止请求尚未结束时退出', (tester) async {
    final source = FakeMemberSource()..roleGate = Completer<void>();
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await tester.tap(find.byKey(const ValueKey('member-role-option-103')));
    await tester.tap(find.byKey(const Key('member-role-save')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('member-role-save')));
    expect(source.roles, [(2, 103)]);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(MemberRolePage), findsOneWidget);
    source.roleGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MemberRolePage), findsNothing);
    expect(
      find.descendant(of: card(2), matching: find.text('面试官')),
      findsOneWidget,
    );
  });
  testWidgets('添加表单必填、原请求字段和成功密码回执', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await inviteSheet(tester);
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    await tester.pumpAndSettle();
    expect(source.invites, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('member-invite-userName')),
      ' synthetic.new ',
    );
    await tester.enterText(
      find.byKey(const ValueKey('member-invite-nickName')),
      ' 新成员 ',
    );
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    await tester.pumpAndSettle();
    expect(source.invites.single, {
      'userName': 'synthetic.new',
      'nickName': '新成员',
      'email': null,
      'dept': null,
      'roleId': 102,
    });
    expect(find.text('添加成功'), findsOneWidget);
    expect(find.textContaining('synthetic-only-password'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.byType(MemberInviteSheet), findsNothing);
    expect(
      find.descendant(
        of: find.byType(MemberOverview),
        matching: find.text('7'),
      ),
      findsOneWidget,
    );
  });
  testWidgets('添加失败保留输入，防重复提交并可重试', (tester) async {
    final source = FakeMemberSource()
      ..inviteFails = true
      ..inviteGate = Completer<void>();
    await mountMembers(tester, source);
    await inviteSheet(tester);
    await tester.enterText(
      find.byKey(const ValueKey('member-invite-userName')),
      'duplicate',
    );
    await tester.enterText(
      find.byKey(const ValueKey('member-invite-nickName')),
      '待添加成员',
    );
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    expect(source.invites.length, 1);
    source.inviteGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('账号已存在'), findsOneWidget);
    expect(find.text('待添加成员'), findsOneWidget);
    source.inviteFails = false;
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    await tester.pumpAndSettle();
    expect(find.text('添加成功'), findsOneWidget);
  });
  testWidgets('写入后刷新失败独立提示，避免重复添加', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await inviteSheet(tester);
    await tester.enterText(
      find.byKey(const ValueKey('member-invite-userName')),
      'synthetic.persisted',
    );
    await tester.enterText(
      find.byKey(const ValueKey('member-invite-nickName')),
      '已添加成员',
    );
    source.loadFails = true;
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    await tester.pumpAndSettle();
    expect(find.text('添加成功'), findsOneWidget);
    expect(source.invites.length, 1);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.textContaining('刷新失败'), findsOneWidget);
    source.loadFails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(source.rows.length, 7);
  });
  testWidgets('加载失败重试、无结果和空成员新增入口', (tester) async {
    final source = FakeMemberSource()..loadFails = true;
    await mountMembers(tester, source);
    expect(find.text('成员加载失败'), findsOneWidget);
    source.loadFails = false;
    source.rows = [];
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('暂无企业成员'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '添加成员').last);
    await tester.pumpAndSettle();
    expect(find.byType(MemberInviteSheet), findsOneWidget);
  });
  for (final config in [
    (const Size(320, 740), 1.0),
    (const Size(320, 740), 2.0),
    (const Size(900, 440), 1.0),
  ]) {
    testWidgets('成员卡片和筛选大字号布局 ${config.$1} ${config.$2}', (tester) async {
      final source = FakeMemberSource();
      source.rows[0].addAll({
        'nickName': '特别长的合成成员姓名用于布局检查',
        'dept': '特别长的企业产品与技术研发协同管理部门',
        'jobTitle': '特别长的企业招聘与技术协同管理职位',
      });
      await mountMembers(tester, source, size: config.$1, scale: config.$2);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('member-filter')));
      await filterSheet(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await openRolePage(tester, 1);
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
    testWidgets('添加抽屉软键盘适配 ${config.$1} ${config.$2}', (tester) async {
      await mountMembers(
        tester,
        FakeMemberSource(),
        size: config.$1,
        scale: config.$2,
      );
      await inviteSheet(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 230);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('member-invite-dept')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .getBottomRight(
              find.byKey(const Key('enterprise-member-invite-submit')),
            )
            .dy,
        lessThan(config.$1.height - 230),
      );
      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
