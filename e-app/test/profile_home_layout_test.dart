import 'package:enterprise_recruiter/features/enterprise/profile/account_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/settings_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/profile_feature_grid.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'profile_page_test.dart' show FakeProfileSource;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(411, 900), 1.0),
    (const Size(411, 900), 2.0),
    (const Size(900, 420), 2.0),
  ]) {
    testWidgets('个人中心在 $size / $scale 倍字号下可滚动且全部入口可见', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final source = FakeProfileSource();
      source.user['nickName'] = '名称较长的企业招聘管理负责人';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              padding: const EdgeInsets.only(top: 24, bottom: 20),
            ),
            child: child!,
          ),
          home: AccountPage(source: source, onLogout: () {}),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(
        find.byKey(const Key('profile-business-card')),
      );
      final header = tester.getRect(find.byKey(const Key('profile-settings')));
      expect(card.top, greaterThanOrEqualTo(header.bottom));
      expect(card.left, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(size.width));
      for (final key in [
        'profile-company-info',
        for (final label in ['部门管理', '招聘团队', '通知模板', '集成配置'])
          'profile-management-$label',
        for (final label in ['人才库', '录播', '改期审批', '笔试管理', '监控监考'])
          'profile-tool-$label',
      ]) {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
        final rect = tester.getRect(target);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
      }
      expect(tester.takeException(), isNull);
      expect(source.saved, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('企业管理各图标触发对应入口且无额外选择面板', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: EnterpriseManagementPanel(onOpenSection: opened.add),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final name in ['部门管理', '招聘团队', '通知模板', '集成配置']) {
      await tester.tap(find.byKey(ValueKey('profile-management-$name')));
      await tester.pumpAndSettle();
      expect(opened.last, name);
    }
    expect(opened.length, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('审批角标显示真实传入数量且不遮挡相邻入口', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opens = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: ProfileFeatureGrid(
              entries: [
                ProfileFeatureEntry(
                  key: const ValueKey('review'),
                  label: '改期审批',
                  feature: ProfileFeature.reschedule,
                  badge: 120,
                  onTap: () => opens++,
                ),
                ProfileFeatureEntry(
                  key: const ValueKey('exam'),
                  label: '笔试管理',
                  feature: ProfileFeature.exams,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsOneWidget);
    final badge = tester.getRect(find.byType(Badge));
    final next = tester.getRect(find.byKey(const ValueKey('exam')));
    expect(badge.right, lessThanOrEqualTo(next.left));
    await tester.tap(find.byKey(const ValueKey('review')));
    expect(opens, 1);
    expect(tester.takeException(), isNull);
  });
}
