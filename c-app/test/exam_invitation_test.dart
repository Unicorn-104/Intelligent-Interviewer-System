import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/features/auth/domain/auth_session.dart';
import 'package:intelligent_interviewer/features/messages/data/message_api.dart';
import 'package:intelligent_interviewer/features/messages/domain/app_message.dart';
import 'package:intelligent_interviewer/features/messages/domain/exam_invitation.dart';
import 'package:intelligent_interviewer/features/messages/presentation/exam_invitation_card.dart';
import 'package:intelligent_interviewer/features/profile/data/profile_api.dart';
import 'package:intelligent_interviewer/features/profile/domain/user_profile.dart';
import 'package:intelligent_interviewer/screens/hr_chat_screen.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';

const _url = 'https://example.org:1269/user/exam?scheduleId=24';
const _content =
    '【笔试邀请·1】1，作答时间 2026-11-26 08:42 ~ 2026-11-27 08:42，试卷时长 10 分钟。请点击链接进入：$_url';

class _Messages extends MessageApi {
  _Messages(super.client, this.content);
  final String content;

  @override
  Future<List<ChatMessage>> fetchHrChat(String token, int sessionId) async => [
    ChatMessage(
      messageId: 1,
      senderId: 9,
      content: content,
      mine: false,
      type: 5,
      createdAt: DateTime(2026, 11, 26),
    ),
  ];
}

class _Profile extends ProfileApi {
  _Profile(super.client);

  @override
  Future<UserProfile> fetchProfile(String token) async =>
      const UserProfile(userId: 12, userName: 'synthetic', nickName: '测试');
}

void main() {
  test('识别历史笔试邀请并完整保留时间、时长及原链接', () {
    final invitation = ExamInvitation.parse(_content)!;
    expect(invitation.title, '1');
    expect(
      invitation.description,
      contains('2026-11-26 08:42 ~ 2026-11-27 08:42'),
    );
    expect(invitation.description, contains('试卷时长 10 分钟'));
    expect(invitation.description, isNot(contains('请点击')));
    expect(invitation.url.toString(), _url);
    expect(
      ChatMessage.fromJson({'type': 1, 'content': _content}).examInvitation,
      isNotNull,
    );
    expect(
      ChatMessage.fromJson({'type': 5, 'content': _content}).examInvitation,
      isNotNull,
    );
    expect(
      ChatMessage.fromJson({'type': 3, 'content': _content}).examInvitation,
      isNull,
    );
    expect(
      ExamInvitation.parse(_content.replaceFirst(_url, '/exam?scheduleId=24')),
      isNotNull,
    );
  });

  test('普通文字、非笔试链接和错误安排编号保持原文', () {
    for (final text in [
      '普通聊天 $_url',
      _content.replaceFirst('】', ''),
      _content.replaceFirst('/user/exam', '/untrusted'),
      _content.replaceFirst('scheduleId=24', 'scheduleId=0'),
      _content.replaceFirst('scheduleId=24', 'scheduleId=abc'),
      '$_content&scheduleId=25',
      _content.replaceFirst('example.org', 'user:pass@example.org'),
      _content.replaceFirst(_url, 'javascript:alert(1)'),
    ]) {
      expect(ExamInvitation.parse(text), isNull, reason: text);
    }
  });

  for (final content in [_content, '无法识别的笔试通知']) {
    testWidgets('聊天气泡正确区分笔试邀请与普通文字：$content', (tester) async {
      final client = ApiClient();
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HrChatScreen(
            session: const AuthSession(
              token: 'synthetic',
              userId: 12,
              userName: 'test',
              nickName: '测试',
            ),
            conversation: AppMessage(
              sourceId: 8,
              category: AppMessageCategory.hr,
              title: '招聘者',
              content: '',
              occurredAt: DateTime(2026),
              unreadCount: 0,
            ),
            messageApi: _Messages(client, content),
            profileApi: _Profile(client),
            pollInterval: Duration.zero,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (content == _content) {
        expect(find.byType(ExamInvitationCard), findsOneWidget);
        expect(find.textContaining('https://'), findsNothing);
      } else {
        expect(find.byType(ExamInvitationCard), findsNothing);
        expect(find.text(content), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('窄屏大字显示完整时间并提供直接进入笔试操作', (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var entered = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 230,
              child: ExamInvitationCard(
                invitation: ExamInvitation.parse(_content)!,
                onTap: () => entered = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('笔试邀请'), findsOneWidget);
    expect(find.textContaining('https://'), findsNothing);
    expect(find.textContaining('试卷时长 10 分钟'), findsOneWidget);
    await tester.ensureVisible(find.text('进入笔试'));
    await tester.tap(find.text('进入笔试'));
    await tester.pumpAndSettle();
    expect(entered, true);
    expect(find.text('复制笔试链接'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
