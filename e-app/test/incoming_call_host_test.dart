import 'package:enterprise_recruiter/features/enterprise/call/data/call_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/call/incoming_call_host.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _IncomingSource extends CallDataSource {
  _IncomingSource(this.call);

  CallInfo? call;
  int rejected = 0;

  @override
  Future<CallInfo?> incoming() async => call;

  @override
  Future<CallInfo> reject(int callId) async {
    rejected++;
    final current = call!;
    call = null;
    return CallInfo.fromJson({
      'callId': callId,
      'sessionId': current.sessionId,
      'mediaType': current.mediaType,
      'status': 'rejected',
      'peerName': current.peerName,
    });
  }
}

void main() {
  testWidgets('来电横幅展示对方与通话类型，拒绝后消失', (tester) async {
    final source = _IncomingSource(
      CallInfo.fromJson({
        'callId': 21,
        'sessionId': 14,
        'mediaType': 2,
        'status': 'ringing',
        'peerId': 2,
        'peerName': '若依',
      }),
    );
    addTearDown(() async => source.call = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: IncomingCallHost(
            source: source,
            pollInterval: const Duration(seconds: 1),
            child: const Center(child: Text('聊天页')),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.text('若依'), findsOneWidget);
    expect(find.text('邀请你视频通话'), findsOneWidget);
    expect(find.byKey(const Key('incoming-call-reject')), findsOneWidget);
    expect(find.byKey(const Key('incoming-call-accept')), findsOneWidget);

    await tester.tap(find.byKey(const Key('incoming-call-reject')));
    await tester.pumpAndSettle();
    expect(source.rejected, 1);
    expect(find.byKey(const Key('incoming-call-reject')), findsNothing);
    expect(find.text('聊天页'), findsOneWidget);
  });
}
