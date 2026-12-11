import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/core/network/api_exception.dart';
import 'package:intelligent_interviewer/features/auth/data/auth_api.dart';
import 'package:intelligent_interviewer/features/auth/data/token_store.dart';
import 'package:intelligent_interviewer/features/auth/presentation/auth_controller.dart';
import 'package:intelligent_interviewer/features/auth/presentation/login_screen.dart';

class _RegistrationApi extends AuthApi {
  _RegistrationApi(super.client);

  int attempts = 0;
  int deliveries = 0;

  @override
  Future<void> sendRegistrationCode(String email) async {
    expect(email, 'candidate@example.test');
    deliveries++;
    if (deliveries == 1) throw const ApiException('验证码发送失败');
  }

  @override
  Future<void> registerEmail({
    required String email,
    required String emailCode,
    required String password,
  }) async {
    expect(email, 'candidate@example.test');
    expect(emailCode, '123456');
    expect(password, 'test-password');
    attempts++;
    if (attempts == 1) throw const ApiException('注册账号已存在');
  }
}

void main() {
  testWidgets('validates, retries, and returns to password login with email', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = ApiClient();
    final api = _RegistrationApi(client);
    final controller = AuthController(
      api: api,
      tokenStore: SecureTokenStore(),
      autoLoadCaptcha: false,
    );
    addTearDown(controller.dispose);
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(controller: controller)),
    );
    final entry = find.text('立即注册');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Candidate@example.test');
    final send = find.widgetWithText(TextButton, '获取验证码');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('验证码发送失败'), findsOneWidget);
    expect(find.text('设置密码（5–20 个字符）'), findsOneWidget);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('验证码已发送，请查收邮件'), findsOneWidget);
    expect(find.textContaining('秒后重发'), findsOneWidget);
    expect(api.deliveries, 2);

    await tester.enterText(fields.at(1), '123456');
    await tester.enterText(fields.at(2), 'test-password');
    await tester.enterText(fields.at(3), 'mismatch');
    final submit = find.widgetWithText(FilledButton, '注册');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('两次输入的密码不一致'), findsOneWidget);
    expect(api.attempts, 0);

    await tester.enterText(fields.at(3), 'test-password');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('注册账号已存在'), findsOneWidget);
    expect(api.attempts, 1);

    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('注册成功，请使用邮箱和密码登录'), findsOneWidget);
    expect(find.text('candidate@example.test'), findsOneWidget);
    expect(find.text('test-password'), findsNothing);
    expect(controller.isAuthenticated, isFalse);
  });
}
