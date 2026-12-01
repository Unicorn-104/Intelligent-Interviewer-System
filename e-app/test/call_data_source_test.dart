import 'package:enterprise_recruiter/features/enterprise/call/data/call_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('通话状态与时长使用统一展示格式', () {
    expect(durationLabel(0), '00:00');
    expect(durationLabel(74), '01:14');
    expect(durationLabel(3661), '01:01:01');

    final active = CallInfo.fromJson({
      'callId': 8,
      'sessionId': 14,
      'mediaType': 2,
      'status': 'active',
      'duration': 22,
    });
    expect(active.video, isTrue);
    expect(active.title, '视频通话');
    expect(active.statusText, '00:22');

    final missed = CallInfo.fromJson({
      'callId': 9,
      'sessionId': 14,
      'mediaType': 1,
      'status': 'missed',
    });
    expect(missed.statusText, '未接听');
  });

  test('通话记录只解析 kind=im_call，岗位卡片等 type=6 不误判', () {
    final record = CallRecord.parse(
      '{"kind":"im_call","callId":6,"mediaType":2,"status":"ended",'
      '"duration":277}',
    );
    expect(record, isNotNull);
    expect(record!.callId, 6);
    expect(record.video, isTrue);
    expect(record.detail, '通话时长 04:37');

    final rejected = CallRecord.parse(
      '{"kind":"im_call","callId":14,"mediaType":2,"status":"rejected"}',
    );
    expect(rejected!.detail, '已拒绝');

    expect(CallRecord.parse('{"kind":"job","jobId":7}'), isNull);
    expect(CallRecord.parse('不是 JSON'), isNull);
  });
}
