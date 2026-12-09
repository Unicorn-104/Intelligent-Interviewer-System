import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../config/app_config.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/enterprise_api_client.dart';
import '../../../../core/network/resource_url.dart';

class CallInfo {
  const CallInfo({
    required this.callId,
    required this.sessionId,
    required this.mediaType,
    required this.status,
    required this.duration,
    this.peerId,
    this.peerName = '对方',
    this.peerAvatar,
    this.room,
    this.connectedAt,
    this.startedAt,
    this.endedAt,
    this.incoming = false,
    this.busy = false,
    this.message,
  });

  factory CallInfo.fromJson(Map<String, dynamic> row) {
    final callId = _int(row['callId']);
    final sessionId = _int(row['sessionId']);
    if (callId == null || sessionId == null) {
      throw const FormatException('通话数据不完整');
    }
    return CallInfo(
      callId: callId,
      sessionId: sessionId,
      mediaType: _int(row['mediaType']) ?? 1,
      status: _text(row['status'], 'ringing'),
      duration: _int(row['duration']) ?? 0,
      peerId: _int(row['peerId']),
      peerName: _text(row['peerName'], '对方'),
      peerAvatar: _text(row['peerAvatar'], ''),
      room: _text(row['room'], ''),
      connectedAt: _serverTime(row['connectedAt']),
      startedAt: _serverTime(row['startedAt']),
      endedAt: _serverTime(row['endedAt']),
      incoming: row['incoming'] == true,
      busy: row['busy'] == true || row['status'] == 'busy',
      message: _text(row['message'], ''),
    );
  }

  final int callId, sessionId, mediaType, duration;
  final int? peerId;
  final String status, peerName;
  final String? peerAvatar, room, message;
  final DateTime? connectedAt, startedAt, endedAt;
  final bool incoming, busy;

  bool get video => mediaType == 2;
  bool get active => status == 'active';
  bool get ringing => status == 'ringing';
  String get title => video ? '视频通话' : '语音通话';

  String get statusText {
    if (status == 'active') {
      return durationLabel(duration);
    }
    if (status == 'ended') {
      return duration > 0 ? '通话时长 ${durationLabel(duration)}' : '通话已结束';
    }
    if (status == 'rejected') return '已拒绝';
    if (status == 'missed') return '未接听';
    if (status == 'cancelled') return '已取消';
    if (status == 'busy') return '忙线未接通';
    return '正在呼叫…';
  }
}

String durationLabel(int seconds) {
  final value = seconds < 0 ? 0 : seconds;
  final hours = value ~/ 3600;
  final minutes = (value % 3600) ~/ 60;
  final secs = value % 60;
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }
  return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

class CallRecord {
  const CallRecord({
    required this.callId,
    required this.video,
    required this.status,
    required this.duration,
  });

  /// 解析 type=6 的通话记录；岗位卡片等其它 type=6 内容返回 null。
  static CallRecord? parse(String content) {
    try {
      final value = jsonDecode(content);
      if (value is! Map || value['kind'] != 'im_call') return null;
      final id = int.tryParse('${value['callId']}');
      if (id == null) return null;
      return CallRecord(
        callId: id,
        video: value['video'] == true || value['mediaType'] == 2,
        status: value['status']?.toString() ?? 'ended',
        duration: int.tryParse('${value['duration']}') ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  final int callId;
  final bool video;
  final String status;
  final int duration;

  String get title => video ? '视频通话' : '语音通话';

  String get detail {
    if (status == 'ended') {
      return duration > 0 ? '通话时长 ${durationLabel(duration)}' : '通话已结束';
    }
    if (status == 'missed') return '未接听';
    if (status == 'rejected') return '已拒绝';
    if (status == 'cancelled') return '已取消';
    if (status == 'busy') return '忙线未接通';
    return '通话已结束';
  }
}

class CallDataSource {
  const CallDataSource({
    this.client,
    this.storage = const FlutterSecureStorage(),
  });

  final EnterpriseApiClient? client;
  final FlutterSecureStorage storage;

  EnterpriseApiClient get _client => client ?? EnterpriseApiClient();

  Future<void> _requireSession() async {
    final token = await storage.read(key: 'enterprise_access_token');
    if (token == null || token.isEmpty) {
      throw const ApiException('登录已失效，请重新登录', code: 401);
    }
  }

  Future<CallInfo> startCall({required int peerId, required bool video}) async {
    await _requireSession();
    if (peerId <= 0) throw const FormatException('聊天对象账号无效');
    final response = await _client.post(
      '/system/im/calls',
      body: {'peerId': peerId, 'mediaType': video ? 2 : 1},
    );
    return CallInfo.fromJson(_data(response));
  }

  Future<CallInfo?> incoming() async {
    await _requireSession();
    final response = await _client.get('/system/im/calls/incoming');
    final data = response['data'];
    if (data is! Map || _int(data['callId']) == null) return null;
    return CallInfo.fromJson(Map<String, dynamic>.from(data));
  }

  Future<CallInfo> getCall(int callId) async {
    await _requireSession();
    return CallInfo.fromJson(
      _data(await _client.get('/system/im/calls/$callId')),
    );
  }

  Future<CallInfo> accept(int callId) => _action(callId, 'accept');

  Future<CallInfo> reject(int callId) => _action(callId, 'reject');

  Future<CallInfo> cancel(int callId) => _action(callId, 'cancel');

  Future<CallInfo> end(int callId) => _action(callId, 'end');

  Future<CallInfo> _action(int callId, String action) async {
    await _requireSession();
    return CallInfo.fromJson(
      _data(await _client.post('/system/im/calls/$callId/$action')),
    );
  }

  Future<Map<String, dynamic>> token(int callId) async {
    await _requireSession();
    final data = _data(await _client.get('/system/im/calls/$callId/token'));
    final url = _text(data['url'], '');
    final value = _text(data['token'], '');
    if (url.isEmpty || value.isEmpty) {
      throw const FormatException('通话连接凭证为空');
    }
    return data;
  }

  String? avatarUrl(String? raw) =>
      resolveResourceUrl(raw, apiBaseUrl: AppConfig.apiBaseUrl);

  Map<String, dynamic> _data(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! Map) throw const FormatException('通话响应格式不正确');
    return Map<String, dynamic>.from(data);
  }
}

int? _int(Object? value) {
  final parsed = int.tryParse('$value');
  return parsed == null || parsed <= 0 ? null : parsed;
}

String _text(Object? value, String fallback) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

DateTime? _serverTime(Object? value) {
  final raw = value?.toString().trim().replaceFirst(' ', 'T') ?? '';
  if (raw.isEmpty) return null;
  final offset = RegExp(r'(?:[zZ]|[+-]\d{2}:?\d{2})$').hasMatch(raw);
  return DateTime.tryParse(offset ? raw : '$raw+08:00')?.toUtc();
}
