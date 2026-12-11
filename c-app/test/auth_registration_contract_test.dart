import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/features/auth/data/auth_api.dart';

void main() {
  test(
    'sends the anonymous candidate registration and email login contracts',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final client = ApiClient(baseUrl: 'http://127.0.0.1:${server.port}');
      addTearDown(client.close);
      final requests = <List<Object?>>[];
      server.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        requests.add([
          request.method,
          request.uri.path,
          request.headers.value(HttpHeaders.authorizationHeader),
          body,
        ]);
        request.response
          ..headers.contentType = ContentType.json
          ..write('{"code":200,"token":"test-token"}');
        await request.response.close();
      });

      final api = AuthApi(client);
      await api.sendRegistrationCode(' Candidate@example.test ');
      await api.registerEmail(
        email: ' Candidate@example.test ',
        emailCode: ' 123456 ',
        password: 'test-password',
      );
      await api.sendLoginEmailCode(' Candidate@example.test ');
      expect(
        await api.loginWithEmailCode(' Candidate@example.test ', ' 654321 '),
        'test-token',
      );
      expect(requests, [
        [
          'POST',
          '/register/email/code',
          null,
          {'email': 'candidate@example.test'},
        ],
        [
          'POST',
          '/register',
          null,
          {
            'email': 'candidate@example.test',
            'emailCode': '123456',
            'password': 'test-password',
            'registerType': 'email',
          },
        ],
        [
          'POST',
          '/candidate/auth/email/code',
          null,
          {'email': 'candidate@example.test'},
        ],
        [
          'POST',
          '/candidate/auth/email/login',
          null,
          {'email': 'candidate@example.test', 'emailCode': '654321'},
        ],
      ]);
    },
  );
}
