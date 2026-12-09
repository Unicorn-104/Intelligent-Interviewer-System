import 'package:enterprise_recruiter/features/enterprise/call/call_page.dart';
import 'package:enterprise_recruiter/features/enterprise/call/data/call_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/conference/conference_room_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCallSource extends CallDataSource {
  FakeCallSource(this.info);

  CallInfo info;
  int getCalls = 0;
  int tokenCalls = 0;

  @override
  Future<CallInfo> getCall(int callId) async {
    getCalls++;
    return info;
  }

  @override
  Future<Map<String, dynamic>> token(int callId) async {
    tokenCalls++;
    return {'url': 'ws://livekit.test', 'token': 'call-token'};
  }

  @override
  String? avatarUrl(String? raw) => null;
}

class FakeCallEngine extends ConferenceRoomEngine {
  ConferenceRoomState _state = const ConferenceRoomState(
    stage: ConferenceRoomStage.connecting,
  );
  int connects = 0;
  int disconnects = 0;
  final List<bool> cameraCalls = [];

  @override
  ConferenceRoomState get state => _state;

  void emit(ConferenceRoomState next) {
    _state = next;
    notifyListeners();
  }

  @override
  Future<void> connect({
    required String url,
    required String token,
    required bool canPublish,
    bool video = true,
  }) async {
    connects++;
    emit(
      ConferenceRoomState(
        stage: ConferenceRoomStage.connected,
        localIdentity: 'u1',
        micEnabled: true,
        cameraEnabled: video,
        canPublish: canPublish,
      ),
    );
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {}

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    cameraCalls.add(enabled);
    emit(
      ConferenceRoomState(
        stage: _state.stage,
        localIdentity: _state.localIdentity,
        remotes: _state.remotes,
        micEnabled: _state.micEnabled,
        cameraEnabled: enabled,
        canPublish: _state.canPublish,
      ),
    );
  }

  @override
  Future<void> flipCamera() async {}

  @override
  Future<void> disconnect() async {
    disconnects++;
    emit(
      ConferenceRoomState(
        stage: ConferenceRoomStage.closed,
        canPublish: _state.canPublish,
      ),
    );
  }
}

CallInfo callInfo({String status = 'ringing', int mediaType = 2}) {
  return CallInfo(
    callId: 7,
    sessionId: 9,
    mediaType: mediaType,
    status: status,
    duration: 0,
    peerId: 2,
    peerName: '强子',
  );
}

void main() {
  testWidgets('主叫视频呼叫等待接听时提前连接以显示本地预览', (tester) async {
    final source = FakeCallSource(callInfo());
    final engine = FakeCallEngine();

    await tester.pumpWidget(
      MaterialApp(
        home: CallPage(
          call: source.info,
          outgoing: true,
          source: source,
          engineFactory: () => engine,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(source.tokenCalls, 1);
    expect(engine.connects, 1);
    expect(find.text('正在呼叫…'), findsOneWidget);

    source.info = callInfo(status: 'active');
    await tester.pump(const Duration(milliseconds: 1600));
    expect(engine.connects, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('语音呼叫等待接听时不提前连接', (tester) async {
    final source = FakeCallSource(callInfo(mediaType: 1));
    final engine = FakeCallEngine();

    await tester.pumpWidget(
      MaterialApp(
        home: CallPage(
          call: source.info,
          outgoing: true,
          source: source,
          engineFactory: () => engine,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(source.tokenCalls, 0);
    expect(engine.connects, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('被叫等待接听时不提前连接，接通后才入会', (tester) async {
    final source = FakeCallSource(callInfo());
    final engine = FakeCallEngine();

    await tester.pumpWidget(
      MaterialApp(
        home: CallPage(
          call: source.info,
          outgoing: false,
          source: source,
          engineFactory: () => engine,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(source.tokenCalls, 0);
    expect(engine.connects, 0);

    source.info = callInfo(status: 'active');
    await tester.pump(const Duration(milliseconds: 1600));
    expect(source.tokenCalls, 1);
    expect(engine.connects, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
