import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/core/network/api_exception.dart';
import 'package:intelligent_interviewer/features/messages/data/message_api.dart';
import 'package:intelligent_interviewer/features/messages/domain/app_message.dart';
import 'package:intelligent_interviewer/features/messages/domain/message_page.dart';
import 'package:intelligent_interviewer/screens/message_detail_screen.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';
import 'company_test_support.dart' show session;

AppMessage _event(int id, AppMessageCategory category) => AppMessage(
  sourceId: id,
  category: category,
  title: '合成通知 $id',
  content: '第 $id 条动态，职位信息和企业发布内容。' * (id.isEven ? 5 : 2),
  occurredAt: DateTime(2026, 12, 1).add(Duration(minutes: id)),
  unreadCount: 0,
  threadType: category == AppMessageCategory.company ? 'COMPANY' : 'SYSTEM',
  threadId: category == AppMessageCategory.company ? 7 : 0,
);

class _History extends MessageApi {
  _History(super.client);
  final requests = <int?>[];
  bool failOlder = false;
  int firstPageCount = 20;
  Completer<MessagePage>? olderGate;
  @override
  Future<MessagePage> fetchEvents(
    String token,
    AppMessage thread, {
    int? beforeId,
  }) async {
    requests.add(beforeId);
    if (beforeId != null && failOlder) throw const ApiException('历史消息加载失败，请重试');
    if (beforeId != null && olderGate != null) return olderGate!.future;
    return MessagePage(
      items: [
        for (
          var id = beforeId == null ? 40 : 20;
          id > (beforeId == null ? 40 - firstPageCount : 0);
          id--
        )
          _event(id, thread.category),
      ],
      hasMore: beforeId == null && firstPageCount == 20,
    );
  }
}

void main() {
  final list = find.byKey(const ValueKey('message-event-history'));
  Finder visibleEvent(String text) =>
      find.descendant(of: list, matching: find.text(text)).hitTestable();
  Future<_History> open(
    WidgetTester tester,
    AppMessageCategory category,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = ApiClient();
    addTearDown(client.close);
    final api = _History(client);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MessageDetailScreen(
          message: _event(40, category),
          session: session,
          messageApi: api,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return api;
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)).first,
      )
      .position;

  for (final count in [1, 2]) {
    testWidgets('$count 条通知不足一屏时顶部排列，底部留白', (tester) async {
      final client = ApiClient();
      addTearDown(client.close);
      final api = _History(client)..firstPageCount = count;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MessageDetailScreen(
            message: _event(40, AppMessageCategory.system),
            session: session,
            messageApi: api,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final topCard = find.byKey(ValueKey('event-${41 - count}'));
      final appBar = find.byType(AppBar);
      expect(
        tester.getTopLeft(topCard).dy - tester.getBottomLeft(appBar).dy,
        closeTo(12, 1),
      );
      expect(find.text('合成通知 40').hitTestable(), findsNWidgets(2));
      if (count == 2) {
        expect(
          tester.getTopLeft(topCard).dy,
          lessThan(
            tester.getTopLeft(find.byKey(const ValueKey('event-40'))).dy,
          ),
        );
      }
      expect(position(tester).maxScrollExtent, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final category in [
    // Both company events and other notifications share the same viewport.
    AppMessageCategory.company,
    AppMessageCategory.system,
  ]) {
    testWidgets('$category 进入即显示最新底部，向历史方向滑动看到以前记录', (tester) async {
      final api = await open(tester, category);
      expect(position(tester).pixels, 0);
      expect(visibleEvent('合成通知 40'), findsOneWidget);
      expect(visibleEvent('合成通知 21'), findsNothing);
      await tester.drag(list, const Offset(0, 480));
      await tester.pumpAndSettle();
      expect(position(tester).pixels, greaterThan(100));
      expect(visibleEvent('合成通知 40'), findsNothing);
      expect(api.requests, [null]);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('加载历史前后原消息位置保持不变，去掉加载入口也不跳动', (tester) async {
    final api = await open(tester, AppMessageCategory.company);
    final scroll = position(tester);
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    final anchor = find.byKey(const ValueKey('event-21'));
    final before = tester.getTopLeft(anchor).dy;
    await tester.tap(find.byKey(const ValueKey('message-load-earlier')));
    await tester.pumpAndSettle();
    expect(api.requests, [null, 21]);
    expect(tester.getTopLeft(anchor).dy, closeTo(before, 1));
    expect(find.byKey(const ValueKey('message-load-earlier')), findsNothing);
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('合成通知 1').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('滚到历史端自动加载，返回期间不重复请求，结果不抢走阅读位置', (tester) async {
    final api = await open(tester, AppMessageCategory.company);
    api.olderGate = Completer();
    final scroll = position(tester);
    for (var i = 0; i < 30 && api.requests.length == 1; i++) {
      await tester.drag(list, const Offset(0, 500));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(api.requests, [null, 21]);
    await tester.drag(list, const Offset(0, -100));
    await tester.pumpAndSettle();
    final offset = scroll.pixels;
    api.olderGate!.complete(
      MessagePage(
        items: [
          for (var id = 20; id > 0; id--)
            _event(id, AppMessageCategory.company),
        ],
        hasMore: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(api.requests, [null, 21]);
    expect(scroll.pixels, closeTo(offset, 1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('历史加载失败后重试仍请求原游标并保留历史阅读位置', (tester) async {
    final api = await open(tester, AppMessageCategory.company);
    position(tester).jumpTo(position(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    api.failOlder = true;
    await tester.tap(find.byKey(const ValueKey('message-load-earlier')));
    await tester.pumpAndSettle();
    expect(find.text('历史消息加载失败，请重试'), findsOneWidget);
    final offset = position(tester).pixels;
    api.failOlder = false;
    await tester.tap(find.text('重新加载'));
    await tester.pumpAndSettle();
    expect(api.requests, [null, 21, 21]);
    expect(position(tester).pixels, closeTo(offset, 1));
    expect(visibleEvent('合成通知 40'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
