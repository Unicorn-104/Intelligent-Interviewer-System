import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/core/network/session_expiry_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/jd_http_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late JdHttpFixture http;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'enterprise_access_token': 'synthetic-session-token',
    });
    http = JdHttpFixture();
  });

  tearDown(() => http.close());

  test('HTTP 401 会广播登录失效，交由登录页统一切换', () async {
    var events = 0;
    void listener() => events++;
    SessionExpiryController.instance.addListener(listener);
    addTearDown(
      () => SessionExpiryController.instance.removeListener(listener),
    );

    http.adapter.status = 401;
    http.adapter.body = {'code': 401, 'msg': '合成登录失效'};

    await expectLater(
      http.client.get('/synthetic/protected'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.isUnauthorized,
          'isUnauthorized',
          isTrue,
        ),
      ),
    );
    expect(events, 1);
  });

  test('HTTP 200 业务码 401 同样会广播登录失效', () async {
    var events = 0;
    void listener() => events++;
    SessionExpiryController.instance.addListener(listener);
    addTearDown(
      () => SessionExpiryController.instance.removeListener(listener),
    );

    http.adapter.status = 200;
    http.adapter.body = {'code': 401, 'msg': '合成登录失效'};

    await expectLater(
      http.client.get('/synthetic/protected'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.isUnauthorized,
          'isUnauthorized',
          isTrue,
        ),
      ),
    );
    expect(events, 1);
  });

  test('未携带令牌的 401 不广播，避免登录失败被误判为会话失效', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var events = 0;
    void listener() => events++;
    SessionExpiryController.instance.addListener(listener);
    addTearDown(
      () => SessionExpiryController.instance.removeListener(listener),
    );

    http.adapter.status = 401;
    http.adapter.body = {'code': 401, 'msg': '合成登录失败'};

    await expectLater(
      http.client.get('/synthetic/protected'),
      throwsA(isA<ApiException>()),
    );
    expect(events, 0);
  });
}
