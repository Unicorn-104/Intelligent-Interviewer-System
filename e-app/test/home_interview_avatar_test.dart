import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enterprise_recruiter/config/app_config.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/home_models.dart';
import 'package:enterprise_recruiter/features/enterprise/dashboard/widgets/home_interview_preview.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class AvatarHeaders implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) =>
      values[name] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class AvatarResponse extends Stream<List<int>> implements HttpClientResponse {
  AvatarResponse(this.statusCode);
  @override
  final int statusCode;
  static final bytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  @override
  int get contentLength => bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<Uint8List>.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class AvatarRequest implements HttpClientRequest {
  AvatarRequest(this.status);
  final int status;
  @override
  final AvatarHeaders headers = AvatarHeaders();
  @override
  Future<HttpClientResponse> close() async => AvatarResponse(status);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class AvatarTransport implements HttpClient {
  final requests = <(Uri, AvatarRequest)>[];
  int status = 200;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final request = AvatarRequest(status);
    requests.add((url, request));
    return request;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AvatarTransport transport;
  setUp(() {
    transport = AvatarTransport();
  });
  tearDown(() {
    debugNetworkImageHttpClientProvider = null;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  Future<void> mount(
    WidgetTester tester,
    bool schedule,
    String? avatar, {
    VoidCallback? onViewCandidate,
  }) async {
    debugNetworkImageHttpClientProvider = () => transport;
    final interview = HomeInterview.fromMap({
      'appointmentId': 1,
      'candidateId': 2,
      'positionId': 3,
      'candidateName': '合成候选人',
      'positionTitle': '合成岗位',
      'candidateAvatar': avatar,
      'startTime': '2030-01-02 10:00',
      'endTime': '2030-01-02 11:00',
      'status': 0,
    })!;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: HomeInterviewPreview(
            interview: interview,
            scheduleStyle: schedule,
            now: () => DateTime.utc(2030, 1, 3),
            onOpen: () {},
            onViewCandidate: onViewCandidate,
          ),
        ),
      ),
    );
    await tester.pump();
    final images = find.byType(Image);
    if (images.evaluate().isNotEmpty && transport.status == 200) {
      final image = tester.widget<Image>(images);
      await tester.runAsync(
        () => precacheImage(
          image.image,
          tester.element(images),
          onError: (_, _) {},
        ),
      );
    }
    await tester.pumpAndSettle();
    debugNetworkImageHttpClientProvider = null;
  }

  for (final schedule in [false, true]) {
    testWidgets('头像正确解码并保持候选人跳转，schedule=$schedule', (tester) async {
      var opened = 0;
      await mount(
        tester,
        schedule,
        'http://old-backend:8080/profile/candidate.png',
        onViewCandidate: () => opened++,
      );
      expect(
        transport.requests.single.$1.toString(),
        '${AppConfig.apiBaseUrl}/profile/candidate.png',
      );
      expect(
        transport.requests.single.$2.headers.values.keys,
        isNot(contains(HttpHeaders.authorizationHeader)),
      );
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(
        find.byIcon(schedule ? Icons.person_rounded : Icons.person_outline),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('home-interview-candidate-1')),
      );
      expect(opened, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('头像加载失败回退默认图标，schedule=$schedule', (tester) async {
      transport.status = 404;
      await mount(tester, schedule, '/profile/missing.png');
      expect(transport.requests.length, 1);
      expect(
        find.byIcon(schedule ? Icons.person_rounded : Icons.person_outline),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('空头像和非法地址不发起请求，schedule=$schedule', (tester) async {
      for (final avatar in [null, '', 'javascript:alert(1)']) {
        await mount(tester, schedule, avatar);
        expect(transport.requests, isEmpty);
        expect(
          find.byIcon(schedule ? Icons.person_rounded : Icons.person_outline),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
