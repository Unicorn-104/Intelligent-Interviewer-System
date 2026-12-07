import 'package:enterprise_recruiter/features/enterprise/profile/data/member_management_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/member_role_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'member_management_page_test.dart'
    show mountMembers, openRolePage, card, filterSheet, apply, inviteSheet;
import 'support/member_management_fixture.dart';

const nameInput = Key('member-role-name');
const addButton = Key('member-role-add');
const doneButton = Key('member-role-save');

Future<void> addRole(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.byKey(nameInput));
  await tester.enterText(find.byKey(nameInput), name);
  await tester.ensureVisible(find.byKey(addButton));
  await tester.tap(find.byKey(addButton));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('新增与删除草稿返回取消，再进入从真实目录读取', (tester) async {
    final source = FakeMemberSource()
      ..customRoles = [const MemberRole(1000, '原有角色', custom: true)];
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await addRole(tester, '招聘协调员');
    await tester.ensureVisible(
      find.byKey(const Key('member-role-delete-1000')),
    );
    await tester.tap(find.byKey(const Key('member-role-delete-1000')));
    expect(source.edits, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(source.customRoles.single.name, '原有角色');
    await openRolePage(tester, 2);
    expect(find.text('招聘协调员'), findsNothing);
    expect(find.text('原有角色'), findsOneWidget);
  });

  testWidgets('完成一次提交新增删除与角色分配，返回后显示持久角色标签与筛选', (tester) async {
    final source = FakeMemberSource()
      ..customRoles = [const MemberRole(1050, '待删除角色', custom: true)];
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await tester.ensureVisible(
      find.byKey(const Key('member-role-delete-1050')),
    );
    await tester.tap(find.byKey(const Key('member-role-delete-1050')));
    await addRole(tester, '招聘协调员');
    expect(source.edits, isEmpty);
    await tester.tap(find.byKey(doneButton));
    await tester.pumpAndSettle();
    final edit = source.edits.single;
    expect(edit.roleId, -1);
    expect(edit.createRoles.single.name, '招聘协调员');
    expect(edit.deleteRoleIds, [1050]);
    expect(find.byType(MemberRolePage), findsNothing);
    expect(
      find.descendant(of: card(2), matching: find.text('招聘协调员')),
      findsOneWidget,
    );
    await filterSheet(tester);
    await tester.tap(find.byKey(const Key('member-role-filter-1000')));
    await apply(tester);
    expect(card(2), findsOneWidget);
    expect(card(1), findsNothing);
    await openRolePage(tester, 2);
    await tester.ensureVisible(
      find.byKey(const Key('member-role-option-1000')),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('member-role-option-1000')),
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('名称校验、删除本地新增不提交、删除选中必须重选', (tester) async {
    final source = FakeMemberSource();
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await addRole(tester, ' HR ');
    expect(find.text('角色名称已存在'), findsOneWidget);
    await addRole(tester, '   ');
    expect(find.text('请输入1至40个字符的角色名称'), findsOneWidget);
    await addRole(tester, '技术面试官');
    await tester.ensureVisible(find.byKey(const Key('member-role-delete--1')));
    await tester.tap(find.byKey(const Key('member-role-delete--1')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.byKey(doneButton)).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const Key('member-role-option-102')));
    await tester.tap(find.byKey(const Key('member-role-option-102')));
    await tester.tap(find.byKey(doneButton));
    await tester.pumpAndSettle();
    expect(source.edits, isEmpty);
  });

  testWidgets('其他成员使用中的角色禁删，当前成员独用可替换后删除', (tester) async {
    final source = FakeMemberSource()
      ..customRoles = [
        const MemberRole(1000, '当前角色', custom: true, memberCount: 1),
        const MemberRole(1001, '其他成员角色', custom: true, memberCount: 1),
      ];
    source.rows[1].addAll({'roleId': 1000, 'roleName': '当前角色'});
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await tester.ensureVisible(
      find.byKey(const Key('member-role-delete-1001')),
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('member-role-delete-1001')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('member-role-delete-1000')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.byKey(doneButton)).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const Key('member-role-option-103')));
    await tester.tap(find.byKey(const Key('member-role-option-103')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(doneButton));
    await tester.pumpAndSettle();
    expect(source.edits.single.deleteRoleIds, [1000]);
  });

  testWidgets('保存失败保留全部草稿供重试', (tester) async {
    final source = FakeMemberSource()..roleFails = true;
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    await addRole(tester, '自定义协调员');
    await tester.tap(find.byKey(doneButton));
    await tester.pumpAndSettle();
    expect(find.byType(MemberRolePage), findsOneWidget);
    expect(source.customRoles, isEmpty);
    source.roleFails = false;
    await tester.tap(find.byKey(doneButton));
    await tester.pumpAndSettle();
    expect(source.customRoles.single.name, '自定义协调员');
    expect(source.edits.length, 2);
    expect(source.edits.first.toJson(), source.edits.last.toJson());
  });

  testWidgets('目录失败能重试，非管理员只读且不可完成', (tester) async {
    final source = FakeMemberSource()..catalogFails = true;
    await mountMembers(tester, source);
    await openRolePage(tester, 2);
    expect(find.text('角色加载失败'), findsOneWidget);
    expect(tester.widget<TextButton>(find.byKey(doneButton)).onPressed, isNull);
    source.catalogFails = false;
    source.canManage = false;
    await tester.tap(find.text('重新加载角色'));
    await tester.pumpAndSettle();
    expect(find.text('仅企业管理员可管理角色'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(nameInput)).enabled, false);
    expect(tester.widget<TextButton>(find.byKey(doneButton)).onPressed, isNull);
  });

  testWidgets('邀请角色目录包含已保存自定义角色', (tester) async {
    final source = FakeMemberSource()
      ..customRoles = [const MemberRole(1000, '协作面试官', custom: true)];
    await mountMembers(tester, source);
    await inviteSheet(tester);
    await tester.ensureVisible(find.byKey(const Key('member-invite-role')));
    await tester.tap(find.byKey(const Key('member-invite-role')));
    await tester.pumpAndSettle();
    expect(find.text('协作面试官'), findsWidgets);
    await tester.tap(find.text('协作面试官').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('member-invite-userName')),
      'synthetic.custom',
    );
    await tester.enterText(
      find.byKey(const Key('member-invite-nickName')),
      '合成成员',
    );
    await tester.tap(find.byKey(const Key('enterprise-member-invite-submit')));
    await tester.pumpAndSettle();
    expect(source.invites.single['roleId'], 1000);
  });

  for (final layout in [
    (const Size(320, 740), 1.0),
    (const Size(320, 740), 2.0),
    (const Size(900, 440), 1.0),
  ]) {
    testWidgets('自定义长角色与输入适配 ${layout.$1} ${layout.$2}', (tester) async {
      final source = FakeMemberSource()
        ..customRoles = [MemberRole(1000, '长角色名称' * 8, custom: true)];
      await mountMembers(tester, source, size: layout.$1, scale: layout.$2);
      await openRolePage(tester, 2);
      await tester.ensureVisible(find.byKey(nameInput));
      await tester.tap(find.byKey(nameInput));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('member-role-delete-1000')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
