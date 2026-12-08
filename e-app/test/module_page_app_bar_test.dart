import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:enterprise_recruiter/widgets/module_page_app_bar.dart';

void main() {
  testWidgets('模块详情标题与返回按钮同高且紧邻', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      appBar: ModulePageAppBar(title: '笔试管理'),
                      body: SizedBox.shrink(),
                    ),
                  ),
                ),
                child: const Text('打开模块'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开模块'));
    await tester.pumpAndSettle();

    final iconRect = tester.getRect(find.byIcon(Icons.arrow_back_rounded));
    final titleFinder = find.text('笔试管理');
    final titleRect = tester.getRect(titleFinder);
    final title = tester.widget<Text>(titleFinder);
    final appBar = tester.widget<AppBar>(find.byType(AppBar));

    expect((iconRect.center.dy - titleRect.center.dy).abs(), lessThan(1));
    expect(titleRect.left, lessThan(50));
    expect(titleRect.left - iconRect.right, lessThanOrEqualTo(14));
    expect(title.style?.fontSize, 18);
    expect(title.style?.fontWeight, FontWeight.w600);
    expect(title.style?.color, AppColors.brand);
    expect(appBar.leadingWidth, 44);
    expect(appBar.titleSpacing, 2);
  });
}
