import 'package:enterprise_recruiter/features/enterprise/notification/message_center_page.dart';
import 'package:enterprise_recruiter/features/enterprise/notification/models/message_view_data.dart';
import 'package:enterprise_recruiter/features/enterprise/notification/widgets/message_avatar.dart';
import 'package:enterprise_recruiter/features/enterprise/notification/widgets/message_center_visuals.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'message_center_page_test.dart' show FakeMessageSource, sessionJson;

Future<void> mount(
  WidgetTester tester,
  FakeMessageSource source, {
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
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          padding: const EdgeInsets.only(top: 24, bottom: 20),
        ),
        child: child!,
      ),
      home: MessageCenterPage(source: source),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(411, 900), 1.0),
    (const Size(411, 900), 2.0),
    (const Size(900, 420), 2.0),
  ]) {
    testWidgets('消息中心在 $size / $scale 倍字号下不重叠且可滚动', (tester) async {
      final source = FakeMessageSource()
        ..sessions = [
          for (var i = 0; i < 15; i++)
            MessageSession.fromJson({
              ...sessionJson(),
              'sessionId': i + 1,
              'peerName': '候选人姓名较长的示例 $i',
              'lastMessage': '【笔试邀请】医疗器械法规注册专员 AI 组卷面试通知，期待沟通',
              'lastMessageAt': '2025-12-03 09:30',
              'unread': i == 0 ? 120 : 0,
            }),
        ];
      await mount(tester, source, size: size, scale: scale);
      final header = tester.getRect(find.byType(MessageCenterHeader));
      final card = tester.getRect(
        find.byKey(const ValueKey('messages-conversation-card')),
      );
      expect(card.top, greaterThanOrEqualTo(header.bottom));
      final system = tester.getRect(find.byKey(const Key('messages-system')));
      final first = tester.getRect(
        find.byKey(const ValueKey('message-session-1')),
      );
      expect(system.bottom, lessThanOrEqualTo(first.top));
      final avatar = find.descendant(
        of: find.byKey(const ValueKey('message-session-1')),
        matching: find.byType(MessageAvatar),
      );
      expect(tester.getRect(avatar).left, greaterThan(card.left));
      expect(find.text('99+'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -1600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final orb = tester.getRect(
        find.byKey(const ValueKey('ai-assistant-orb')),
      );
      expect(orb.bottom, lessThanOrEqualTo(size.height - 20));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('空会话保留系统入口和图文提示，不产生虚构未读', (tester) async {
    final source = FakeMessageSource()
      ..sessions = []
      ..notices = [];
    await mount(tester, source, size: const Size(320, 640), scale: 2);
    expect(find.byType(MessageCenterBackdrop), findsOneWidget);
    expect(find.byKey(const Key('messages-system')), findsOneWidget);
    expect(find.byType(MessageCenterEmpty), findsOneWidget);
    expect(find.text('暂无聊天会话'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('messages-read-all')))
          .onPressed,
      isNull,
    );
    expect(source.readAllCalls, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('下拉刷新更新最新摘要与未读，长摘要保持单行', (tester) async {
    final source = FakeMessageSource();
    await mount(tester, source);
    source.sessions = [
      MessageSession.fromJson({
        ...sessionJson(),
        'lastMessage': '刷新后的最新消息内容很长，需要保持单行并省略以适应手机屏幕',
        'unread': 21,
      }),
    ];
    await tester.drag(find.byType(ListView).first, const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(find.text('21'), findsOneWidget);
    final preview = tester.widget<Text>(
      find.text('刷新后的最新消息内容很长，需要保持单行并省略以适应手机屏幕'),
    );
    expect(preview.maxLines, 1);
    expect(preview.overflow, TextOverflow.ellipsis);
    expect(source.readCalls, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
