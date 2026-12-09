import 'dart:async';

import 'package:enterprise_recruiter/features/enterprise/profile/department_management_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/department_form_dialog.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/department_sheets.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/department_tree.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/department_fixture.dart';

Future<void> mountDepartments(
  WidgetTester tester,
  FakeDepartmentSource source, {
  Size size = const Size(411, 900),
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
      home: DepartmentManagementPage(source: source),
    ),
  );
  await tester.pumpAndSettle();
}

Finder row(int id) => find.byKey(ValueKey('enterprise-department-$id'));
Future<void> open(WidgetTester tester, int id) async {
  await tester.tap(row(id));
  await tester.pumpAndSettle();
}

Future<void> filter(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('department-filter')));
  await tester.pumpAndSettle();
}

Future<void> applyFilter(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('department-filter-apply')));
  await tester.pumpAndSettle();
}

Future<void> search(WidgetTester tester, String value) async {
  await tester.enterText(find.byKey(const Key('department-search')), value);
  await tester.pumpAndSettle();
}

Future<void> deleteSheet(WidgetTester tester, int id) async {
  await tester.ensureVisible(find.byKey(ValueKey('department-more-$id')));
  await tester.tap(find.byKey(ValueKey('department-more-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('enterprise-department-delete-$id')));
  await tester.pumpAndSettle();
}

void main() {
  test('逐级节点与异常层级安全处理', () {
    final directory = DepartmentDirectory(departments());
    expect(directory.roots.map((d) => d['id']), [1]);
    expect(directory.children(1).map((d) => d['id']), [2, 5]);
    expect(directory.path(3).map((d) => d['id']), [1, 2, 3]);
    final broken = DepartmentDirectory([
      {'id': 1, 'parentId': 99},
      {'id': 2, 'parentId': 3},
      {'id': 3, 'parentId': 2},
    ]);
    expect(broken.roots.length, 2);
    expect(broken.path(2).length, 2);
    expect(broken.children(2), isEmpty);
  });
  testWidgets('首页只显示直属部门，行内无操作图标，统计紧凑', (tester) async {
    await mountDepartments(tester, FakeDepartmentSource());
    expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isFalse);
    expect(row(2), findsOneWidget);
    expect(row(5), findsOneWidget);
    expect(row(3), findsNothing);
    expect(row(4), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(tester.getSize(row(2)).height, closeTo(72, 6));
    expect(
      tester.getSize(find.byType(DepartmentOverview)).height,
      lessThan(85),
    );
    for (final label in ['部门总数', '在职成员', '在招岗位']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
  testWidgets('逐级详情和返回保留上下级关系', (tester) async {
    await mountDepartments(tester, FakeDepartmentSource());
    await open(tester, 2);
    expect(row(3), findsOneWidget);
    expect(row(4), findsOneWidget);
    expect(row(5), findsNothing);
    await open(tester, 3);
    expect(find.text('暂无下级部门'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(row(4), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(row(5), findsOneWidget);
  });
  testWidgets('深层搜索直接命中并显示组织路径', (tester) async {
    await mountDepartments(tester, FakeDepartmentSource());
    await search(tester, '前端');
    expect(row(3), findsOneWidget);
    expect(row(2), findsNothing);
    expect(find.text('示例科技（总部） / 产品研发部'), findsOneWidget);
    await open(tester, 3);
    expect(find.text('前端研发组'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('前端'), findsOneWidget);
    expect(row(3), findsOneWidget);
  });
  testWidgets('搜索与负责人状态筛选组合，不新增业务请求', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await filter(tester);
    await tester.tap(find.byKey(const ValueKey('department-field-leader')));
    await tester.tap(find.byKey(const ValueKey('department-status-0')));
    await applyFilter(tester);
    await search(tester, '设计负责人');
    expect(row(5), findsOneWidget);
    expect(row(2), findsNothing);
    expect(source.loads, 1);
    await search(tester, '设计中心');
    expect(find.text('未找到匹配部门'), findsOneWidget);
  });
  testWidgets('筛选关闭取消草稿，清除确定恢复组织目录', (tester) async {
    await mountDepartments(tester, FakeDepartmentSource());
    await filter(tester);
    await tester.tap(find.byKey(const ValueKey('department-status-0')));
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(row(2), findsOneWidget);
    await filter(tester);
    await tester.tap(find.byKey(const ValueKey('department-status-0')));
    await applyFilter(tester);
    expect(row(2), findsNothing);
    await filter(tester);
    await tester.tap(find.text('清除'));
    await applyFilter(tester);
    expect(row(2), findsOneWidget);
  });
  testWidgets('筛选页为全屏分栏而非底部弹窗，小屏大字号不溢出', (tester) async {
    await mountDepartments(
      tester,
      FakeDepartmentSource(),
      size: const Size(320, 740),
      scale: 2,
    );
    await filter(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('筛选部门'), findsOneWidget);
    expect(
      find.byKey(const Key('department-filter-category-0')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('department-filter-scroll')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('无搜索结果可清空恢复，点击外部释放焦点', (tester) async {
    await mountDepartments(tester, FakeDepartmentSource());
    await search(tester, '不存在');
    expect(find.text('未找到匹配部门'), findsOneWidget);
    await tester.tap(find.text('部门总数'));
    await tester.pump();
    final input = tester.widget<EditableText>(find.byType(EditableText));
    expect(input.focusNode.hasFocus, false);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(row(2), findsOneWidget);
  });
  testWidgets('FAB 打开底部新建表单并保存一级部门', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await tester.tap(find.byKey(const Key('enterprise-management-add')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(DepartmentFormSheet), findsOneWidget);
    await tester.enterText(find.byKey(const Key('department-name')), '  法务部  ');
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pumpAndSettle();
    expect(source.created.single, {
      'parentId': 0,
      'name': '法务部',
      'leader': null,
      'orderNum': 0,
    });
    expect(find.text('法务部'), findsOneWidget);
  });
  testWidgets('详情新增预选上级，刷新当前层级', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await open(tester, 2);
    await tester.tap(find.byKey(const Key('department-add-child')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('department-name')), '算法组');
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pumpAndSettle();
    expect(source.created.single['parentId'], 2);
    expect(find.text('算法组'), findsOneWidget);
  });
  testWidgets('详情编辑原字段与状态并同步刷新', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await open(tester, 2);
    await tester.tap(find.byKey(const ValueKey('department-more-2')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('enterprise-department-edit-2')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('department-parent')), findsNothing);
    await tester.enterText(find.byKey(const Key('department-name')), '新的研发部门');
    await tester.enterText(find.byKey(const Key('department-leader')), '新负责人');
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, '停用'));
    await tester.tap(find.widgetWithText(ChoiceChip, '停用'));
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pumpAndSettle();
    expect(source.updated.single.$2['status'], 0);
    expect(source.updated.single.$2['parentId'], 1);
    expect(find.text('负责人：新负责人'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('新的研发部门'), findsOneWidget);
  });
  testWidgets('表单校验、重复提交保护与失败保留输入后重试', (tester) async {
    final source = FakeDepartmentSource()
      ..saveGate = Completer<void>()
      ..saveFails = true;
    await mountDepartments(tester, source);
    await tester.tap(find.byKey(const Key('enterprise-management-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pumpAndSettle();
    expect(source.created, isEmpty);
    await tester.enterText(find.byKey(const Key('department-name')), '运营部');
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    expect(source.created.length, 1);
    source.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('示例保存失败'), findsOneWidget);
    expect(find.text('运营部'), findsOneWidget);
    source.saveFails = false;
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pumpAndSettle();
    expect(source.created.length, 2);
    expect(find.byType(DepartmentFormSheet), findsNothing);
  });
  testWidgets('成员与子部门的删除保护及去向说明', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await open(tester, 2);
    await deleteSheet(tester, 2);
    expect(find.textContaining('成员不会自动转移'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('department-confirm-delete')),
          )
          .onPressed,
      isNull,
    );
    expect(source.deleted, isEmpty);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('部门详情'), findsOneWidget);
  });
  testWidgets('空部门删除必须确认，取消不请求，成功回到上一级', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await open(tester, 2);
    await open(tester, 3);
    await deleteSheet(tester, 3);
    expect(source.deleted, isEmpty);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(source.deleted, isEmpty);
    await deleteSheet(tester, 3);
    await tester.tap(find.byKey(const Key('department-confirm-delete')));
    await tester.pumpAndSettle();
    expect(source.deleted, [3]);
    expect(row(3), findsNothing);
    expect(row(4), findsOneWidget);
  });
  testWidgets('删除失败不退出，保留服务端校验并可重试', (tester) async {
    final source = FakeDepartmentSource()..deleteFails = true;
    await mountDepartments(tester, source);
    await open(tester, 2);
    await open(tester, 3);
    await deleteSheet(tester, 3);
    await tester.tap(find.byKey(const Key('department-confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.text('服务端发现部门仍有成员'), findsOneWidget);
    expect(find.byType(DepartmentDeleteSheet), findsOneWidget);
    source.deleteFails = false;
    await tester.tap(find.byKey(const Key('department-confirm-delete')));
    await tester.pumpAndSettle();
    expect(row(4), findsOneWidget);
  });
  testWidgets('加载失败重试与空状态新增入口', (tester) async {
    final source = FakeDepartmentSource()..loadFails = true;
    await mountDepartments(tester, source);
    expect(find.text('部门加载失败'), findsOneWidget);
    source.loadFails = false;
    source.rows = [];
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('暂无部门数据'), findsOneWidget);
    await tester.tap(find.byKey(const Key('department-empty-add')));
    await tester.pumpAndSettle();
    expect(find.byType(DepartmentFormSheet), findsOneWidget);
  });
  testWidgets('写入成功但刷新失败不误报保存失败', (tester) async {
    final source = FakeDepartmentSource();
    await mountDepartments(tester, source);
    await tester.tap(find.byKey(const Key('enterprise-management-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('department-name')), '保存成功部门');
    source.loadFails = true;
    await tester.tap(find.byKey(const Key('enterprise-department-save')));
    await tester.pumpAndSettle();
    expect(find.byType(DepartmentFormSheet), findsNothing);
    expect(find.textContaining('刷新失败'), findsOneWidget);
    expect(source.created.length, 1);
    source.loadFails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('保存成功部门'), findsOneWidget);
  });
  for (final config in [
    (const Size(320, 740), 1.0),
    (const Size(320, 740), 2.0),
    (const Size(900, 440), 1.0),
  ]) {
    testWidgets('逐级列表与详情布局 ${config.$1} ${config.$2}', (tester) async {
      final source = FakeDepartmentSource();
      source.rows[1]['name'] = '超长部门名称用于验证移动端显示和文字缩放';
      await mountDepartments(tester, source, size: config.$1, scale: config.$2);
      expect(tester.takeException(), isNull);
      await open(tester, 2);
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
    testWidgets('底部表单与键盘适配 ${config.$1} ${config.$2}', (tester) async {
      await mountDepartments(
        tester,
        FakeDepartmentSource(),
        size: config.$1,
        scale: config.$2,
      );
      await tester.tap(find.byKey(const Key('enterprise-management-add')));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 230);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('department-order')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .getBottomRight(find.byKey(const Key('enterprise-department-save')))
            .dy,
        lessThan(config.$1.height - 230),
      );
      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
