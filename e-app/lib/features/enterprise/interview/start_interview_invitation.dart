import 'package:flutter/material.dart';

import '../../../api/interview_room_api.dart' as room;
import '../conference/conference_room_page.dart';
import '../dashboard/home_models.dart';

typedef EnterAppointment =
    Future<Map<String, dynamic>> Function(int appointmentId);
typedef InterviewRoomBuilder =
    Widget Function(Map<String, dynamic> session);

bool _starting = false;

/// 首页/面试日程点击「开始面试」：直接进入会议，不再发送聊天邀请或打开会话。
///
/// 后端入口会校验预约是否已到「开始前 5 分钟」，并在必要时补建场次、发送
/// 站内提醒和面试卡片；客户端只负责拿场次上下文并打开会议室。
Future<void> startInterviewDirect(
  BuildContext context,
  HomeInterview interview, {
  EnterAppointment? enter,
  InterviewRoomBuilder? roomBuilder,
}) async {
  if (_starting) return;
  _starting = true;
  try {
    final messenger = ScaffoldMessenger.of(context);
    final appointmentId = _id(interview.raw['appointmentId']);
    if (appointmentId == null) {
      messenger.showSnackBar(
        const SnackBar(
          duration: Duration(milliseconds: 1500),
          content: Text('面试信息不完整，无法进入会议'),
        ),
      );
      return;
    }
    final Map<String, dynamic> session;
    try {
      session = await (enter ?? room.enterAppointment)(appointmentId);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1800),
          content: Text('进入面试失败：$error'),
        ),
      );
      return;
    }
    if (session.isEmpty || _id(session['sessionId']) == null) {
      messenger.showSnackBar(
        const SnackBar(
          duration: Duration(milliseconds: 1800),
          content: Text('面试场次尚未准备好，请稍后重试'),
        ),
      );
      return;
    }
    if (!context.mounted) {
      _starting = false;
      return;
    }
    // 请求已完成，先释放防重复标记再进入会议室；会议室本身会覆盖当前页面。
    _starting = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            (roomBuilder ?? _defaultRoom)(Map<String, dynamic>.from(session)),
      ),
    );
  } finally {
    _starting = false;
  }
}

Widget _defaultRoom(Map<String, dynamic> session) =>
    ConferenceRoomPage(session: session);

int? _id(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}');
}
