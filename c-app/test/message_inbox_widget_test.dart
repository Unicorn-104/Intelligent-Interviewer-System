import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/core/network/api_exception.dart';
import 'package:intelligent_interviewer/features/messages/data/message_api.dart';
import 'package:intelligent_interviewer/features/messages/domain/app_message.dart';
import 'package:intelligent_interviewer/features/messages/domain/message_page.dart';
import 'package:intelligent_interviewer/screens/messages_screen.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';

import 'company_test_support.dart' show session;

AppMessage inboxRow(
  int id,
  String title,
  String content, {
  String type = 'HR',
  int unread = 0,
}) => AppMessage(
  sourceId: id,
  category: type == 'HR'
      ? AppMessageCategory.hr
      : type == 'COMPANY'
      ? AppMessageCategory.company
      : AppMessageCategory.system,
  title: title,
  content: content,
  occurredAt: DateTime.now().subtract(const Duration(days: 1, hours: 2)),
  unreadCount: unread,
  threadType: type,
  threadId: type == 'SYSTEM' ? 0 : id,
);

class InboxScenario extends MessageApi {
  InboxScenario(super.client);
  List<AppMessage> first = [
    inboxRow(14, '云端 HR－王经理', '方便沟通岗位吗？', unread: 3),
    inboxRow(13, '星海科技', '发布了新的设计岗位', type: 'COMPANY'),
    inboxRow(12, '云端科技 · 面试通知', '邀请参加面试', type: 'INTERVIEW', unread: 1),
    inboxRow(11, '系统通知', '欢迎使用', type: 'SYSTEM'),
  ];
  List<AppMessage> next = [
    inboxRow(10, '远程 HR', 'TypeScript 工程师正在招聘', unread: 1),
  ];
  final counts = {'HR': 4, 'COMPANY': 0, 'SYSTEM': 1};
  final cursors = <int?>[];
  bool failMark = false;

  @override
  Future<MessagePage> fetchThreads(String token, {AppMessage? before}) async {
    cursors.add(before?.sourceId);
    return MessagePage(
      items: before == null ? first : next,
      hasMore: before == null,
      unreadCounts: Map.of(counts),
    );
  }

  @override
  Future<void> markAllRead(String token) async {
    if (failMark) throw const ApiException('未读状态更新失败，请重试');
    first = first.map((item) => item.copyWith(unreadCount: 0)).toList();
    next = next.map((item) => item.copyWith(unreadCount: 0)).toList();
    counts.updateAll((_, _) => 0);
  }
}

Widget inboxApp(
  InboxScenario api, {
  ValueChanged<int>? onUnread,
  double scale = 1,
}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: MessagesScreen(
    session: session,
    messageApi: api,
    onUnreadChanged: onUnread ?? (_) {},
  ),
);

void main() {
  testWidgets('inbox filters and search preserve global unread totals', (
    tester,
  ) async {
    final client = ApiClient();
    addTearDown(client.close);
    final api = InboxScenario(client);
    var unread = 0;
    await tester.pumpWidget(inboxApp(api, onUnread: (value) => unread = value));
    await tester.pumpAndSettle();
    expect(unread, 5);
    expect(find.text('信息中心'), findsNothing);
    expect(find.text('云端 HR－王经理'), findsOneWidget);
    expect(find.text('星海科技'), findsOneWidget);

    expect(find.text('信息'), findsOneWidget);
    expect(find.text('求职动态及时掌握，不错过重要机会'), findsNothing);
    final all = find.byKey(const ValueKey('inbox-filter-all'));
    final readAll = find.byKey(const ValueKey('inbox-mark-all-read'));
    expect(tester.getCenter(readAll).dy, closeTo(tester.getCenter(all).dy, 1));
    expect(find.text('云端科技 · 面试通知'), findsOneWidget);
    expect(unread, 5);
    await tester.tap(find.byKey(const ValueKey('inbox-filter-unread')));
    await tester.pumpAndSettle();
    expect(find.text('星海科技'), findsNothing);
    expect(find.text('云端 HR－王经理'), findsOneWidget);
    expect(unread, 5);
    await tester.tap(find.byKey(const ValueKey('inbox-filter-company')));
    await tester.pumpAndSettle();
    expect(find.text('星海科技'), findsOneWidget);
    expect(find.text('云端 HR－王经理'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('inbox-filter-interviews')));
    await tester.pumpAndSettle();
    expect(find.text('星海科技'), findsNothing);
    expect(find.text('云端科技 · 面试通知'), findsOneWidget);
    await tester.tap(all);
    await tester.enterText(find.byType(TextField), '星海');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.text('星海科技'), findsOneWidget);
    expect(find.text('云端 HR－王经理'), findsNothing);
    expect(api.cursors, [null]);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.text('云端 HR－王经理'), findsOneWidget);
    expect(unread, 5);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'search keeps pagination available when the first page has no match',
    (tester) async {
      final client = ApiClient();
      addTearDown(client.close);
      final api = InboxScenario(client);
      await tester.pumpWidget(inboxApp(api));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'typescript');
      await tester.tap(find.text('搜索'));
      await tester.pumpAndSettle();
      expect(find.text('没有找到相关会话'), findsOneWidget);
      await tester.ensureVisible(find.text('加载更多'));
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('远程 HR'), findsOneWidget);
      expect(find.text('没有找到相关会话'), findsNothing);
      expect(api.cursors, [null, 11]);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(api.cursors, [null, 11, null]);
      expect(find.text('远程 HR'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'typescript',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'mark all read retries failures without losing conversations or search',
    (tester) async {
      final client = ApiClient();
      addTearDown(client.close);
      final api = InboxScenario(client)..failMark = true;
      var unread = 0;
      await tester.pumpWidget(
        inboxApp(api, onUnread: (value) => unread = value),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '云端');
      await tester.tap(find.text('搜索'));
      await tester.tap(find.text('全部已读'));
      await tester.pumpAndSettle();
      expect(find.text('未读状态更新失败，请重试'), findsOneWidget);
      expect(unread, 5);
      expect(find.text('云端 HR－王经理'), findsOneWidget);
      api.failMark = false;
      await tester.tap(find.text('全部已读'));
      await tester.pumpAndSettle();
      expect(unread, 0);
      expect(find.text('云端 HR－王经理'), findsOneWidget);
      expect(find.text('云端科技 · 面试通知'), findsOneWidget);
      expect(find.byTooltip('3 条未读信息'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '云端',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'inbox fits narrow enlarged text and identifies valid HR invitations',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = ApiClient();
      addTearDown(client.close);
      final api = InboxScenario(client);
      api.first.add(
        inboxRow(
          9,
          '邀请 HR',
          '【面试邀请·工程师】请查看安排 https://example.org/conference-join?token=synthetic_room_123456',
          unread: 100,
        ),
      );
      await tester.pumpWidget(inboxApp(api, scale: 1.4));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('inbox-filter-strip')),
        const Offset(-240, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('inbox-filter-interviews')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('邀请 HR'));
      expect(find.text('邀请 HR'), findsOneWidget);
      expect(find.text('面试邀请 · 工程师'), findsOneWidget);
      expect(find.byTooltip('100 条未读信息'), findsOneWidget);
      expect(find.textContaining('synthetic_room_123456'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
