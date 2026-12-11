import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/app.dart';
import 'package:intelligent_interviewer/screens/main_shell.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/features/auth/data/auth_api.dart';
import 'package:intelligent_interviewer/features/auth/data/token_store.dart';
import 'package:intelligent_interviewer/features/auth/presentation/auth_controller.dart';
import 'package:intelligent_interviewer/features/auth/presentation/login_screen.dart';
import 'package:intelligent_interviewer/features/auth/domain/auth_session.dart';
import 'package:intelligent_interviewer/features/auth/domain/captcha_challenge.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';

class _MemoryTokenStore implements TokenStore {
  String? token;

  @override
  Future<void> clear() async => token = null;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;
}

class _LoginApi extends AuthApi {
  _LoginApi(super.client);

  int captchaCalls = 0;
  int loginCalls = 0;

  @override
  Future<CaptchaChallenge> fetchCaptcha() async {
    captchaCalls++;
    return const CaptchaChallenge(enabled: true, uuid: 'synthetic-challenge');
  }

  @override
  Future<String> login({
    required String username,
    required String password,
    String? code,
    String? uuid,
  }) async {
    loginCalls++;
    expect(username, 'synthetic-user');
    expect(password, 'synthetic-password');
    expect(code, '1234');
    expect(uuid, 'synthetic-challenge');
    return 'synthetic-token';
  }

  @override
  Future<AuthSession> getSession(String token) async => AuthSession(
    token: token,
    userId: 17,
    userName: 'synthetic-user',
    nickName: '合成用户',
  );
}

void main() {
  for (final mode in ['密码登录', '验证码登录']) {
    testWidgets('returns from $mode to guest home without authenticating', (
      tester,
    ) async {
      final client = ApiClient();
      final api = _LoginApi(client);
      final store = _MemoryTokenStore();
      final controller = AuthController(
        api: api,
        tokenStore: store,
        autoLoadCaptcha: false,
      );
      addTearDown(controller.dispose);
      addTearDown(client.close);
      await tester.pumpWidget(
        IntelligentInterviewerApp(authController: controller),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '登录'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      if (mode == '验证码登录') {
        await tester.tap(find.text(mode));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('email-code-form')), findsOneWidget);
        expect(find.text('获取验证码'), findsOneWidget);
        expect(find.text('验证'), findsOneWidget);
        expect(find.text('收不到验证码？'), findsOneWidget);
        expect(find.text('更换邮箱'), findsNothing);
        expect(find.text('+86'), findsNothing);
      }
      await tester.tap(find.byKey(const ValueKey('login-back-home')));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
      expect(controller.session, isNull);
      expect(store.token, isNull);
      expect(api.loginCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('shows the password login experience by default', (tester) async {
    final client = ApiClient();
    final controller = AuthController(
      api: AuthApi(client),
      tokenStore: _MemoryTokenStore(),
      autoLoadCaptcha: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('欢迎回来'), findsOneWidget);
    expect(find.text('密码登录'), findsOneWidget);
    expect(find.text('邮箱 / 手机号 / 登录账号'), findsOneWidget);
    expect(find.text('登录'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    client.close();
  });

  for (final width in [320.0, 393.0]) {
    testWidgets(
      'login validates captcha and agreement with keyboard at width $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final client = ApiClient();
        final api = _LoginApi(client);
        final store = _MemoryTokenStore();
        final controller = AuthController(api: api, tokenStore: store);
        addTearDown(controller.dispose);
        addTearDown(client.close);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.4 : 1)),
              child: child!,
            ),
            home: LoginScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(api.captchaCalls, 1);
        await tester.ensureVisible(find.byIcon(Icons.refresh));
        await tester.tap(find.byIcon(Icons.refresh));
        await tester.pumpAndSettle();
        expect(api.captchaCalls, 2);
        final login = find.widgetWithText(FilledButton, '登录');
        await tester.ensureVisible(login);
        await tester.pumpAndSettle();
        await tester.tap(login);
        await tester.pumpAndSettle();
        expect(find.text('请输入登录密码'), findsWidgets);
        expect(api.loginCalls, 0);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'synthetic-user');
        await tester.enterText(fields.at(1), 'synthetic-password');
        await tester.ensureVisible(find.byTooltip('显示密码'));
        await tester.tap(find.byTooltip('显示密码'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: fields.at(1),
                  matching: find.byType(EditableText),
                ),
              )
              .obscureText,
          isFalse,
        );
        await tester.enterText(fields.at(2), '1234');
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        await tester.ensureVisible(login);
        await tester.pumpAndSettle();
        await tester.tap(login);
        await tester.pumpAndSettle();
        expect(api.loginCalls, 0);
        expect(find.text('请先阅读并同意用户协议和隐私政策'), findsOneWidget);
        await tester.ensureVisible(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Checkbox));
        await tester.ensureVisible(login);
        await tester.pumpAndSettle();
        await tester.tap(login);
        await tester.pumpAndSettle();
        expect(api.loginCalls, 1);
        expect(controller.isAuthenticated, isTrue);
        expect(store.token, 'synthetic-token');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
