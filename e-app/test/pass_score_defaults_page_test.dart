import 'package:enterprise_recruiter/api/pass_score_defaults_api.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/pass_score_defaults_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> openPage(
    WidgetTester tester, {
    PassScoreDefaultsLoader? load,
    PassScoreDefaultsSaver? save,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) =>
                        PassScoreDefaultsPage(load: load, save: save),
                  ),
                ),
                child: const Text('打开默认比例'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开默认比例'));
    await tester.pumpAndSettle();
  }

  testWidgets('加载企业默认比例并展示三项滑块', (tester) async {
    await openPage(
      tester,
      load: () async =>
          const PassScoreDefaults(ai: 35, exam: 72, interview: 68),
    );

    expect(find.text('通过分默认比例'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    expect(find.text('保存默认比例'), findsNothing);
    expect(find.byKey(const Key('pass-default-ai')), findsOneWidget);
    expect(find.byKey(const Key('pass-default-exam')), findsOneWidget);
    expect(find.byKey(const Key('pass-default-interview')), findsOneWidget);
    expect(find.text('35%'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('68%'), findsOneWidget);
    expect(find.text('默认通过比例'), findsOneWidget);
    expect(find.text('岗位通过分设置中的「恢复默认」会使用这里的比例，已保存的岗位比例不会被改动。'), findsNothing);
    final slider = tester.widget<Slider>(
      find.byKey(const Key('pass-default-ai-slider')),
    );
    expect(slider.min, 0);
    expect(slider.max, 100);
    expect(find.text('1%'), findsNothing);
    expect(find.text('注：通过比例设为 0% 时，所有候选人均视为通过该阶段。'), findsOneWidget);
  });

  testWidgets('调整 AI 比例后统一保存三项默认值', (tester) async {
    PassScoreDefaults? saved;
    await openPage(
      tester,
      load: () async => const PassScoreDefaults(),
      save: (defaults) async {
        saved = defaults;
        return defaults;
      },
    );

    tester
        .widget<Slider>(find.byKey(const Key('pass-default-ai-slider')))
        .onChanged!(45);
    await tester.pump();
    expect(find.text('45%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pass-default-save')));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.ai, 45);
    expect(saved!.exam, 70);
    expect(saved!.interview, 70);
    expect(find.text('打开默认比例'), findsOneWidget);
  });

  testWidgets('保存失败保留当前比例并提示', (tester) async {
    await openPage(
      tester,
      load: () async => const PassScoreDefaults(),
      save: (_) async => throw Exception('offline'),
    );

    tester
        .widget<Slider>(find.byKey(const Key('pass-default-interview-slider')))
        .onChanged!(58);
    await tester.pump();
    await tester.tap(find.byKey(const Key('pass-default-save')));
    await tester.pumpAndSettle();

    expect(find.text('58%'), findsOneWidget);
    expect(find.text('保存失败，请重试'), findsOneWidget);
    expect(find.text('通过分默认比例'), findsOneWidget);
  });

  testWidgets('AI 比例可设为 0% 并提交', (tester) async {
    PassScoreDefaults? saved;
    await openPage(
      tester,
      load: () async => const PassScoreDefaults(),
      save: (defaults) async {
        saved = defaults;
        return defaults;
      },
    );

    tester
        .widget<Slider>(find.byKey(const Key('pass-default-ai-slider')))
        .onChanged!(0);
    await tester.pump();
    expect(find.text('0%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pass-default-save')));
    await tester.pumpAndSettle();
    expect(saved?.ai, 0);
  });

  test('0% 默认比例不会被回退为 1%', () {
    final defaults = PassScoreDefaults.fromJson(const {
      'ai': 0,
      'exam': 70,
      'interview': 70,
    });
    expect(defaults.ai, 0);
  });
}
