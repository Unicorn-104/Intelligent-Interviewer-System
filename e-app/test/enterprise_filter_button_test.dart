import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:enterprise_recruiter/widgets/enterprise_filter_button.dart';

void main() {
  testWidgets('筛选条件生效时显示蓝点，无筛选时不显示', (tester) async {
    var tapped = 0;
    Future<void> pump({required bool active}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: EnterpriseFilterButton(
              buttonKey: const Key('filter-button'),
              badgeKey: const Key('filter-dot'),
              active: active,
              onPressed: () => tapped++,
            ),
          ),
        ),
      ),
    );

    await pump(active: false);
    expect(find.byKey(const Key('filter-button')), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    expect(
      tester.widget<Badge>(find.byKey(const Key('filter-dot'))).isLabelVisible,
      isFalse,
    );

    await pump(active: true);
    expect(
      tester.widget<Badge>(find.byKey(const Key('filter-dot'))).isLabelVisible,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('filter-button')));
    expect(tapped, 1);
  });
}
