import 'package:enterprise_recruiter/features/enterprise/jobs/job_publish_page.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/widgets/job_publish_field_row.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'job_publish_page_test.dart' show options;

void main() {
  for (final (size, scale) in [
    (const Size(320, 700), 1.0),
    (const Size(320, 700), 2.0),
    (const Size(411, 900), 1.0),
    (const Size(411, 900), 2.0),
    (const Size(900, 420), 2.0),
  ]) {
    testWidgets('岗位发布在 $size / $scale 倍字号下字段与按钮可用', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var submits = 0;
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
          home: JobPublishPage(
            loadOptions: options,
            submitJob: (body) async {
              submits++;
              return {'posId': 1};
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final key in [
        'job-title',
        'job-salary-min',
        'job-salary-max',
        'job-responsibilities',
        'job-requirements',
        'job-add-skill',
      ]) {
        final target = find.byKey(Key(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
        final rect = tester.getRect(target);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      }
      final field = find.byKey(const Key('job-title'));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.enterText(field, '合成输入验证岗位');
      tester.view.viewInsets = FakeViewPadding(
        bottom: size.height < 500 ? 100 : 220,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(field).controller!.text, '合成输入验证岗位');
      expect(submits, 0);
      final footer = tester.getRect(
        find.byKey(const Key('job-publish-action')),
      );
      expect(footer.bottom, lessThanOrEqualTo(size.height - 20));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('常规屏幕的字段名在输入框左侧，必填校验仍显示在对应字段', (tester) async {
    tester.view.physicalSize = const Size(411, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobPublishPage(loadOptions: options),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byWidgetPredicate(
      (widget) => widget is JobPublishFieldRow && widget.label == '岗位名称 *',
    );
    final label = find.descendant(of: row, matching: find.byType(Text)).first;
    final input = find.byKey(const Key('job-title'));
    expect(
      tester.getRect(label).right,
      lessThanOrEqualTo(tester.getRect(input).left),
    );
    await tester.tap(find.byKey(const Key('job-publish-action')));
    await tester.pumpAndSettle();
    expect(find.text('请填写岗位名称'), findsOneWidget);
    expect(find.text('确认发布'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
