import 'package:enterprise_recruiter/features/enterprise/profile/member_management_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/member_management_data_source.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/member_management_fixture.dart';

Future<void> mountMembers(
  WidgetTester tester,
  FakeMemberSource source, {
  Size size = const Size(411, 1000),
  double scale = 1,
  Widget Function(Map<String, dynamic> session)? chatPageBuilder,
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
      home: MemberManagementPage(
        source: source,
        chatPageBuilder: chatPageBuilder,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder card(int id) => find.byKey(ValueKey('enterprise-member-$id'));
Finder chat(int id) => find.byKey(ValueKey('enterprise-member-chat-$id'));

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

void main() {
  test('招聘者本地筛选兼容真实角色、部门和姓名账号', () {
    final members = memberFixtures().where(memberEnabled).toList();
    expect(members.length, 4);
    expect(
      filterMembers(members, 'HR.A', (
        roleId: 102,
        department: '人力资源部',
      )).single['userId'],
      2,
    );
    expect(filterMembers(members, '李文', allMemberFilters).single['userId'], 3);
    expect(
      filterMembers(members, '', (
        roleId: null,
        department: '产品研发部',
      )).single['userId'],
      3,
    );
    expect(
      filterMembers(
        members,
        'synthetic.product',
        allMemberFilters,
      ).single['userId'],
      3,
    );
    expect(filterMembers(members, 'synthetic.hr.b', allMemberFilters), isEmpty);
  });

  testWidgets('只展示已启用招聘者，不出现任何成员管理操作', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    for (final id in [1, 2, 3, 4]) {
      expect(card(id), findsOneWidget);
    }
    for (final id in [5, 6]) {
      expect(card(id), findsNothing);
    }
    expect(find.text('招聘团队'), findsOneWidget);
    expect(find.text('共 4 位招聘者'), findsOneWidget);
    for (final text in ['添加成员', '成员总数', '启用成员', '停用成员', '角色管理', '成员操作']) {
      expect(find.text(text), findsNothing);
    }
    expect(find.byKey(const Key('enterprise-management-invite')), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(PopupMenuButton<int>), findsNothing);
    expect(
      find.byKey(const ValueKey('enterprise-member-status-1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('enterprise-member-more-1')),
      findsNothing,
    );
    expect(find.text('人力资源部 · 招聘经理'), findsOneWidget);
    expect(find.text('招聘经理'), findsNothing);
    expect(find.text('管理员'), findsOneWidget);
    expect(find.text('当前登录账号'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('本人不显示会话入口，其他招聘者整卡可进入会话', (tester) async {
    final source = FakeMemberSource();
    Map<String, dynamic>? opened;
    await mountMembers(
      tester,
      source,
      chatPageBuilder: (session) {
        opened = session;
        return const Scaffold(body: Text('合成成员聊天'));
      },
    );
    expect(chat(1), findsNothing);
    expect(find.text('我'), findsOneWidget);
    expect(chat(2), findsOneWidget);
    expect(chat(3), findsOneWidget);
    expect(chat(4), findsOneWidget);
    final avatar = find.byKey(const ValueKey('enterprise-member-avatar-2'));
    expect(avatar, findsOneWidget);
    expect(tester.getSize(avatar), const Size(46, 46));
    expect(
      find.descendant(of: card(2), matching: find.text('人力资源部 · 招聘顾问')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('enterprise-member-unread-2')),
      findsNothing,
    );
    expect(find.text('明天下午两点面试，请准时参加'), findsNothing);
    expect(find.text('暂无消息，打个招呼吧'), findsNothing);
    final cardRect = tester.getRect(card(2));
    final chatRect = tester.getRect(chat(2));
    expect(chatRect, cardRect);
    expect(chatRect.height, greaterThanOrEqualTo(60));
    expect(find.text('发消息'), findsNothing);
    await tester.tap(chat(2));
    await tester.pumpAndSettle();
    expect(find.text('合成成员聊天'), findsOneWidget);
    expect(opened, {
      'peerId': 2,
      'peerName': '张明远',
      'peerAvatar': '',
      'fromMemberManagement': true,
    });
  });

  test('成员接口缺头像时用本人资料和会话头像补齐', () {
    final rows = [
      {'userId': 1, 'avatar': ''},
      {'userId': 2},
      {'userId': 3, 'avatar': '/profile/storage/avatars/3/existing.jpg'},
    ];
    final enriched = withMemberAvatars(
      rows,
      const MemberAvatarHints(
        currentUserId: 1,
        currentAvatar: '/profile/storage/avatars/1/self.jpg',
        peers: {2: '/profile/storage/avatars/2/hr.png'},
      ),
    );
    expect(enriched[0]['avatar'], '/profile/storage/avatars/1/self.jpg');
    expect(enriched[1]['avatar'], '/profile/storage/avatars/2/hr.png');
    expect(enriched[2]['avatar'], '/profile/storage/avatars/3/existing.jpg');
    expect(rows[0]['avatar'], '');
    expect(rows[1].containsKey('avatar'), isFalse);
  });

  testWidgets('本人和已有会话成员显示真实头像，聊天继续携带头像', (tester) async {
    final source = FakeMemberSource()
      ..selfAvatar = '/profile/storage/avatars/1/self.jpg'
      ..peerAvatars = {2: '/profile/storage/avatars/2/hr.png'};
    Map<String, dynamic>? opened;
    await mountMembers(
      tester,
      source,
      chatPageBuilder: (session) {
        opened = session;
        return const Scaffold(body: Text('合成成员聊天'));
      },
    );
    for (final entry in {
      1: '/profile/storage/avatars/1/self.jpg',
      2: '/profile/storage/avatars/2/hr.png',
    }.entries) {
      final image = tester.widget<Image>(
        find.descendant(of: card(entry.key), matching: find.byType(Image)),
      );
      expect((image.image as NetworkImage).url, contains(entry.value));
    }
    await tester.tap(chat(2));
    await tester.pumpAndSettle();
    expect(opened?['peerAvatar'], '/profile/storage/avatars/2/hr.png');
  });

  testWidgets('每位招聘者独立白色卡片，无外层边框与最新消息', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    for (final id in [1, 2, 3, 4]) {
      final container = tester.widget<Container>(card(id));
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, AppColors.canvas);
      expect(decoration.border, isNull);
      expect(decoration.borderRadius, BorderRadius.circular(12));
    }
    final first = tester.getRect(card(1));
    final next = tester.getRect(card(3));
    expect(next.top - first.bottom, lessThanOrEqualTo(36));
    expect(find.byType(Divider), findsNothing);
    expect(find.text('当前登录账号'), findsNothing);
    expect(find.text('暂无消息，打个招呼吧'), findsNothing);
  });

  test('按姓名拼音首字母分组并保持字母顺序', () {
    final sections = groupMembersByInitial(
      memberFixtures().where(memberEnabled).toList(),
    );
    expect(sections.map((section) => section.letter), ['H', 'L', 'W', 'Z']);
    expect(sections.first.members.first['userId'], 1);
    expect(sections.last.members.first['userId'], 2);
    expect(memberInitial('乔瑟夫'), 'Q');
    expect(memberInitial('alice'), 'A');
    expect(memberInitial('123'), '#');
  });

  testWidgets('按字母分组展示并支持右侧索引', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    for (final letter in ['H', 'L', 'W', 'Z']) {
      expect(find.byKey(ValueKey('member-section-$letter')), findsOneWidget);
      final rail = find.byKey(ValueKey('member-index-$letter'));
      expect(rail, findsOneWidget);
      final text = tester.widget<Text>(
        find.descendant(of: rail, matching: find.byType(Text)),
      );
      expect(text.style?.color, AppColors.interactive);
    }
    expect(find.byKey(const ValueKey('member-index-I')), findsOneWidget);
    final inactive = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('member-index-I')),
        matching: find.byType(Text),
      ),
    );
    expect(inactive.style?.color, AppColors.hairline);
    await tester.tap(find.byKey(const ValueKey('member-index-Z')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('字母索引滚动到对应的姓名分组', (tester) async {
    final names = [
      'Alice',
      'Bob',
      'Cathy',
      'David',
      'Eva',
      'Frank',
      'Grace',
      'Henry',
      'Ivy',
      'Jack',
      'Kevin',
      'Lily',
    ];
    final source = FakeMemberSource()
      ..rows = [
        for (var index = 0; index < names.length; index++)
          {
            'userId': 100 + index,
            'nickName': names[index],
            'userName': 'member.$index',
            'dept': '人力资源部',
            'jobTitle': '招聘顾问',
            'roleId': 102,
            'enabled': true,
          },
      ];
    await mountMembers(tester, source, size: const Size(320, 480));
    final target = find.byKey(const ValueKey('member-section-H'));
    expect(tester.getRect(target).top, greaterThan(480));
    await tester.tap(find.byKey(const ValueKey('member-index-H')));
    await tester.pumpAndSettle();
    expect(tester.getRect(target).top, inInclusiveRange(0, 480));
    expect(tester.takeException(), isNull);
  });

  testWidgets('无法识别当前账号时不显示任何发消息入口', (tester) async {
    final source = FakeMemberSource()..selfId = null;
    await mountMembers(tester, source);
    expect(find.byKey(const Key('enterprise-member-1')), findsOneWidget);
    expect(find.byKey(const Key('enterprise-member-2')), findsOneWidget);
    expect(chat(1), findsNothing);
    expect(chat(2), findsNothing);
    expect(find.text('我'), findsNothing);
  });

  testWidgets('姓名和账号搜索，触摸外部释放焦点并保留关键词', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    await memberSearch(tester, 'HR.A');
    expect(card(2), findsOneWidget);
    expect(card(1), findsNothing);
    await tester.tap(find.text('招聘团队'));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      false,
    );
    expect(find.text('HR.A'), findsOneWidget);
    await memberSearch(tester, '李文轩');
    expect(card(3), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(card(1), findsOneWidget);
  });

  testWidgets('搜索无结果保留只读空态，不提供成员操作', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    await memberSearch(tester, '不存在的招聘者');
    expect(find.text('未找到招聘者'), findsOneWidget);
    expect(find.text('试试其他关键词，或调整筛选条件'), findsOneWidget);
    expect(find.text('重置查询'), findsNothing);
    expect(find.text('添加成员'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('无启用招聘者时展示只读空态，小屏大字号不溢出', (tester) async {
    final source = FakeMemberSource();
    source.rows = source.rows.map((row) => {...row, 'enabled': false}).toList();
    await mountMembers(tester, source, size: const Size(320, 740), scale: 2);
    expect(find.text('暂无招聘者'), findsOneWidget);
    expect(find.text('企业暂未配置招聘账号，请联系管理员在管理端添加'), findsOneWidget);
    expect(find.text('添加成员'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('筛选仅保留角色和部门，可应用、清除并显示结果数', (tester) async {
    await mountMembers(tester, FakeMemberSource());
    await filterSheet(tester);
    expect(find.text('筛选招聘者'), findsOneWidget);
    for (var index = 0; index < 2; index++) {
      expect(
        find.byKey(ValueKey('member-filter-category-$index')),
        findsOneWidget,
      );
    }
    expect(
      find.byKey(const ValueKey('member-status-filter-false')),
      findsNothing,
    );
    expect(find.text('账号状态'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('member-role-filter-103')));
    await apply(tester);
    expect(card(3), findsOneWidget);
    expect(card(4), findsOneWidget);
    expect(card(1), findsNothing);
    expect(find.text('当前 2 位 · 共 4 位'), findsOneWidget);
    await filterSheet(tester);
    await tester.tap(
      find.byKey(const ValueKey('member-department-filter-产品研发部')),
    );
    await apply(tester);
    expect(card(3), findsOneWidget);
    expect(card(4), findsNothing);
    await filterSheet(tester);
    await tester.tap(find.byKey(const Key('member-filter-clear')));
    await apply(tester);
    expect(card(1), findsOneWidget);
    expect(card(2), findsOneWidget);
  });

  testWidgets('下拉刷新重新读取招聘团队并保留搜索条件', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await memberSearch(tester, '张明远');
    expect(source.loads, 1);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(source.loads, 2);
    expect(
      find.descendant(of: card(2), matching: find.text('张明远')),
      findsOneWidget,
    );
  });

  testWidgets('加载失败可重试，空团队显示管理端配置提示', (tester) async {
    final source = FakeMemberSource()..loadFails = true;
    await mountMembers(tester, source);
    expect(find.text('招聘团队加载失败'), findsOneWidget);
    source.loadFails = false;
    source.rows = [];
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('暂无招聘者'), findsOneWidget);
    expect(find.text('企业暂未配置招聘账号，请联系管理员在管理端添加'), findsOneWidget);
    expect(find.text('添加成员'), findsNothing);
  });

  for (final config in [
    (const Size(320, 740), 1.0),
    (const Size(320, 740), 2.0),
    (const Size(900, 440), 1.0),
  ]) {
    testWidgets('招聘者卡片和筛选大字号布局 ${config.$1} ${config.$2}', (tester) async {
      final source = FakeMemberSource();
      source.rows[0].addAll({
        'nickName': '特别长的合成招聘者姓名用于布局检查',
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
      expect(tester.takeException(), isNull);
    });
  }
}
