import 'dart:async';

import 'package:enterprise_recruiter/core/network/api_client.dart';
import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/core/network/session_expiry_controller.dart';
import 'package:enterprise_recruiter/features/enterprise/login_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _LoginClient extends ApiClient {
  final calls = <({String method, String path, Map<String, Object?>? body})>[];
  Completer<Map<String, dynamic>>? loginGate;
  Object? loginError;
  Object? sessionError;
  Object? captchaError;
  bool captchaEnabled = false;
  String captchaUuid = 'synthetic-captcha-1';
  String captchaImage =
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAADklEQVR4nGP4DwYMEAoAU7oL9ZisIGcAAAAASUVORK5CYII=';
  Completer<Map<String, dynamic>>? captchaGate;
  Map<String, dynamic>? captchaResponse;
  List<({String method, String path, Map<String, Object?>? body})>
  get authCalls => calls.where((call) => call.path != '/captchaImage').toList();

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    String? token,
    Map<String, Object?>? query,
  }) async {
    calls.add((method: 'GET', path: path, body: null));
    if (path == '/captchaImage') {
      if (captchaError != null) throw captchaError!;
      if (captchaGate != null) return captchaGate!.future;
      return captchaResponse ??
          {
            'code': 200,
            'captchaEnabled': captchaEnabled,
            if (captchaEnabled) 'uuid': captchaUuid,
            if (captchaEnabled) 'img': captchaImage,
          };
    }
    if (sessionError != null) throw sessionError!;
    return {'code': 200};
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    calls.add((method: 'POST', path: path, body: body));
    if (path == '/logout') return {'code': 200};
    if (loginError != null) throw loginError!;
    if (loginGate != null) return loginGate!.future;
    return {'code': 200, 'token': 'synthetic-session'};
  }
}

Future<void> _settleLogin(WidgetTester tester) async {
  await tester.pump();
  // Image codecs complete on the engine's real event loop, outside fake time.
  for (var attempt = 0; attempt < 100; attempt++) {
    if (find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _mount(
  WidgetTester tester,
  _LoginClient client, {
  Size size = const Size(420, 900),
  double scale = 1,
  double keyboard = 0,
  Map<String, String> stored = const {},
  bool settle = true,
  Duration captchaTimeout = const Duration(seconds: 10),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  FlutterSecureStorage.setMockInitialValues(Map<String, String>.of(stored));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(scale),
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: LoginPage(
          client: client,
          captchaTimeout: captchaTimeout,
          authenticatedBuilder: (context, onLogout) => Scaffold(
            body: TextButton(
              onPressed: onLogout,
              child: const Text('合成工作台：退出'),
            ),
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await _settleLogin(tester);
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _fill(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('enterprise-login-username')),
    '  synthetic-hr  ',
  );
  await tester.enterText(
    find.byKey(const ValueKey('enterprise-login-password')),
    'synthetic-password',
  );
}

Future<void> _agree(WidgetTester tester) async {
  final checkbox = find.byKey(const ValueKey('enterprise-login-agreement'));
  await tester.ensureVisible(checkbox);
  if (tester.widget<Checkbox>(checkbox).value == false) {
    await tester.tap(checkbox);
    await tester.pump();
  }
}

Future<void> _submit(WidgetTester tester, {bool agree = true}) async {
  if (agree) await _agree(tester);
  final submit = find.byKey(const ValueKey('enterprise-login-submit'));
  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pump();
}

void main() {
  late _LoginClient client;
  setUp(() => client = _LoginClient());
  tearDown(() => client.close());

  testWidgets('展示企业品牌与双模式入口，默认密码登录且遵循验证码关闭状态', (tester) async {
    await _mount(tester, client);
    expect(find.text('智能面试官'), findsOneWidget);
    expect(find.text('企业招聘服务'), findsOneWidget);
    expect(find.text('欢迎回来'), findsOneWidget);
    expect(find.text('密码登录'), findsOneWidget);
    expect(find.text('邮箱登录'), findsOneWidget);
    expect(client.calls.single.path, '/captchaImage');
    expect(
      find.byKey(const ValueKey('enterprise-login-captcha')),
      findsNothing,
    );
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(Card), findsOneWidget);
    expect(client.authCalls, isEmpty);
  });

  testWidgets('空表单保持原校验，不发送登录请求', (tester) async {
    await _mount(tester, client);
    await _submit(tester);
    await _settleLogin(tester);
    expect(find.text('请输入企业账号'), findsOneWidget);
    expect(find.text('请输入密码'), findsOneWidget);
    expect(client.authCalls, isEmpty);
  });

  testWidgets('未勾选用户协议和隐私政策时禁止登录并提示', (tester) async {
    await _mount(tester, client);
    await _fill(tester);
    await _submit(tester, agree: false);
    await _settleLogin(tester);

    expect(client.authCalls, isEmpty);
    expect(find.text('请先阅读并同意《用户协议》和《隐私政策》'), findsOneWidget);
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const ValueKey('enterprise-login-agreement')),
          )
          .value,
      isFalse,
    );
    expect(
      await const FlutterSecureStorage().read(key: 'enterprise_access_token'),
      isNull,
    );

    await _submit(tester);
    await _settleLogin(tester);
    expect(client.authCalls.map((call) => call.path), ['/login', '/getInfo']);
    expect(find.text('合成工作台：退出'), findsOneWidget);
  });

  testWidgets('密码默认隐藏，显隐切换保留已输入内容', (tester) async {
    await _mount(tester, client);
    await _fill(tester);
    final password = find.byKey(const ValueKey('enterprise-login-password'));
    TextField field() => tester.widget<TextField>(
      find.descendant(of: password, matching: find.byType(TextField)),
    );
    expect(field().obscureText, isTrue);
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(field().obscureText, isFalse);
    expect(field().controller!.text, 'synthetic-password');
    await tester.tap(find.byTooltip('隐藏密码'));
    await tester.pump();
    expect(field().obscureText, isTrue);
    expect(client.authCalls, isEmpty);
  });

  testWidgets('提交中禁止重复登录，参数和登录后验证保存流程不变', (tester) async {
    client.loginGate = Completer<Map<String, dynamic>>();
    await _mount(tester, client);
    await _fill(tester);
    await _submit(tester);
    final submit = find.byKey(const ValueKey('enterprise-login-submit'));
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(submit);
    await tester.pump();
    expect(client.authCalls, hasLength(1));
    expect(client.authCalls.single.body, {
      'loginType': 'account_password',
      'username': 'synthetic-hr',
      'password': 'synthetic-password',
    });
    client.loginGate!.complete({'code': 200, 'token': 'synthetic-session'});
    await _settleLogin(tester);
    expect(client.authCalls.map((call) => call.path), ['/login', '/getInfo']);
    expect(find.text('合成工作台：退出'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'enterprise_access_token'),
      'synthetic-session',
    );
  });

  testWidgets('登录失败显示原错误信息，账号密码保留且可重试', (tester) async {
    client.loginError = const ApiException('合成账号或密码错误');
    await _mount(tester, client);
    await _fill(tester);
    await _submit(tester);
    await _settleLogin(tester);
    expect(find.text('合成账号或密码错误'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNotNull,
    );
    client.loginError = null;
    await _submit(tester);
    await _settleLogin(tester);
    expect(find.text('合成工作台：退出'), findsOneWidget);
  });

  testWidgets('恢复已有会话并退出，保留原验证与本地清理行为', (tester) async {
    await _mount(
      tester,
      client,
      stored: {'enterprise_access_token': 'synthetic-existing-session'},
    );
    expect(find.text('合成工作台：退出'), findsOneWidget);
    expect(client.authCalls.single.path, '/getInfo');
    await tester.tap(find.text('合成工作台：退出'));
    await _settleLogin(tester);
    expect(find.text('欢迎回来'), findsOneWidget);
    expect(client.authCalls.last.path, '/logout');
    expect(
      await const FlutterSecureStorage().read(key: 'enterprise_access_token'),
      isNull,
    );
  });

  testWidgets('已登录会话收到401时立即返回登录页并清理令牌', (tester) async {
    await _mount(
      tester,
      client,
      stored: {'enterprise_access_token': 'synthetic-existing-session'},
    );
    expect(find.text('合成工作台：退出'), findsOneWidget);

    SessionExpiryController.instance.expire();
    await _settleLogin(tester);

    expect(find.text('合成工作台：退出'), findsNothing);
    expect(find.text('欢迎回来'), findsOneWidget);
    expect(find.text('登录已失效，请重新登录'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('enterprise-login-password')),
      findsOneWidget,
    );
    expect(
      await const FlutterSecureStorage().read(key: 'enterprise_access_token'),
      isNull,
    );
    expect(
      client.calls.where((call) => call.path == '/captchaImage').length,
      1,
    );
  });

  testWidgets('恢复会话网络失败保留令牌，重试成功恢复工作台', (tester) async {
    client.sessionError = const ApiException('合成连接超时');
    await _mount(
      tester,
      client,
      stored: {'enterprise_access_token': 'synthetic-existing-session'},
    );
    expect(find.text('合成连接超时'), findsOneWidget);
    expect(find.text('使用其他账号登录'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'enterprise_access_token'),
      'synthetic-existing-session',
    );
    client.sessionError = null;
    await tester.tap(find.text('重试'));
    await _settleLogin(tester);
    expect(find.text('合成工作台：退出'), findsOneWidget);
  });

  for (final sample in [
    (const Size(320, 640), 1.0, 0.0),
    (const Size(320, 640), 2.0, 0.0),
    (const Size(320, 640), 1.0, 260.0),
    (const Size(360, 800), 1.0, 0.0),
    (const Size(360, 800), 1.0, 280.0),
    (const Size(412, 915), 1.0, 0.0),
    (const Size(440, 979), 1.0, 0.0),
    (const Size(440, 979), 1.3, 0.0),
    (const Size(900, 420), 1.0, 180.0),
  ]) {
    testWidgets('登录页在 ${sample.$1} 字号 ${sample.$2} 键盘 ${sample.$3} 不溢出', (
      tester,
    ) async {
      await _mount(
        tester,
        client,
        size: sample.$1,
        scale: sample.$2,
        keyboard: sample.$3,
      );
      await _fill(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('enterprise-login-submit')),
      );
      await _settleLogin(tester);
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('enterprise-login-submit')).hitTestable(),
        findsOneWidget,
      );
    });
  }
  testWidgets('验证码开启时显示真实图片，校验必填并提交 code 和 uuid', (tester) async {
    client.captchaEnabled = true;
    await _mount(tester, client);
    await _fill(tester);
    await _submit(tester);
    await _settleLogin(tester);
    expect(find.text('请输入图形验证码'), findsOneWidget);
    expect(client.authCalls, isEmpty);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('enterprise-login-captcha-refresh')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('enterprise-login-captcha')),
      '  7  ',
    );
    await _submit(tester);
    await _settleLogin(tester);
    expect(client.authCalls.first.body, {
      'loginType': 'password',
      'username': 'synthetic-hr',
      'password': 'synthetic-password',
      'code': '7',
      'uuid': 'synthetic-captcha-1',
    });
    expect(find.text('合成工作台：退出'), findsOneWidget);
  });

  testWidgets('点击图形验证码刷新并清空旧答案，登录失败后重新获取新验证码', (tester) async {
    client.captchaEnabled = true;
    await _mount(tester, client);
    await _fill(tester);
    final captcha = find.byKey(const ValueKey('enterprise-login-captcha'));
    await tester.enterText(captcha, 'old-answer');
    client.captchaUuid = 'synthetic-captcha-2';
    final image = find.byKey(
      const ValueKey('enterprise-login-captcha-refresh'),
    );
    await tester.ensureVisible(image);
    await tester.tap(image);
    await _settleLogin(tester);
    final field = tester.widget<TextField>(
      find.descendant(of: captcha, matching: find.byType(TextField)),
    );
    expect(field.controller!.text, isEmpty);
    client.loginError = const ApiException('合成验证码错误');
    await tester.enterText(captcha, '2');
    await _submit(tester);
    await _settleLogin(tester);
    expect(client.authCalls.single.body!['uuid'], 'synthetic-captcha-2');
    expect(find.text('合成验证码错误'), findsOneWidget);
    expect(
      client.calls.where((call) => call.path == '/captchaImage'),
      hasLength(3),
    );
    expect(
      tester
          .widget<TextField>(
            find.descendant(of: captcha, matching: find.byType(TextField)),
          )
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('验证码加载失败时禁止绕过，重试后按服务端开关恢复登录', (tester) async {
    client.captchaError = const ApiException('合成验证码请求超时');
    await _mount(tester, client);
    await _fill(tester);
    expect(find.text('合成验证码请求超时'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNull,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(client.authCalls, isEmpty);
    client.captchaError = null;
    final retry = find.byKey(const ValueKey('enterprise-login-captcha-retry'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await _settleLogin(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNotNull,
    );
    await _submit(tester);
    await _settleLogin(tester);
    expect(client.authCalls.first.body!['loginType'], 'account_password');
  });

  for (final invalid in <Map<String, dynamic>>[
    {'captchaEnabled': true},
    {'captchaEnabled': true, 'uuid': 'synthetic', 'img': 'bad-base64'},
    {'captchaEnabled': true, 'uuid': 'synthetic', 'img': 'aGVsbG8='},
    {'captchaEnabled': 'false'},
  ]) {
    testWidgets('验证码响应异常保持禁止登录：${invalid.keys}', (tester) async {
      client.captchaResponse = invalid;
      await _mount(tester, client);
      expect(find.text('图形验证码加载失败，请重试'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('enterprise-login-submit')),
            )
            .onPressed,
        isNull,
      );
      expect(client.authCalls, isEmpty);
    });
  }

  testWidgets('验证码请求未完成时按钮禁用，响应完成才可提交', (tester) async {
    client.captchaGate = Completer<Map<String, dynamic>>();
    await _mount(tester, client, settle: false);
    expect(find.text('正在加载登录验证…'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNull,
    );
    client.captchaGate!.complete({'code': 200, 'captchaEnabled': false});
    await _settleLogin(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('验证码请求超时后显示网络提示，迟到响应不覆盖错误态', (tester) async {
    client.captchaGate = Completer<Map<String, dynamic>>();
    await _mount(
      tester,
      client,
      settle: false,
      captchaTimeout: const Duration(milliseconds: 200),
    );
    expect(find.text('正在加载登录验证…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.textContaining('连接登录服务超时'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNull,
    );

    client.captchaGate!.complete({'code': 200, 'captchaEnabled': false});
    await tester.pump();
    expect(find.textContaining('连接登录服务超时'), findsOneWidget);

    client.captchaGate = null;
    await tester.tap(
      find.byKey(const ValueKey('enterprise-login-captcha-retry')),
    );
    await _settleLogin(tester);
    expect(find.textContaining('连接登录服务超时'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('enterprise-login-submit')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('360dp 手机验证码输入与图片上下排布，不挤压表单', (tester) async {
    client.captchaEnabled = true;
    await _mount(tester, client, size: const Size(360, 800));
    final captcha = find.byKey(const ValueKey('enterprise-login-captcha'));
    final refresh = find.byKey(
      const ValueKey('enterprise-login-captcha-refresh'),
    );
    await tester.ensureVisible(captcha);
    final captchaRect = tester.getRect(captcha);
    final refreshRect = tester.getRect(refresh);
    expect(captchaRect.width, greaterThan(240));
    expect(refreshRect.top, greaterThanOrEqualTo(captchaRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏隐藏招聘插画，宽屏才展示，避免压住标题', (tester) async {
    await _mount(tester, client, size: const Size(360, 800));
    expect(find.byType(Image), findsNothing);
    await _mount(tester, client, size: const Size(440, 979));
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('邮箱登录发送验证码并完成邮箱验证码登录', (tester) async {
    await _mount(tester, client);
    await tester.tap(find.byKey(const ValueKey('login-mode-email')));
    await _settleLogin(tester);

    final email = find.byKey(const ValueKey('enterprise-login-email'));
    final code = find.byKey(const ValueKey('enterprise-login-email-code'));
    expect(email, findsOneWidget);
    expect(code, findsOneWidget);
    expect(find.text('邮箱'), findsOneWidget);
    expect(find.text('邮箱验证码'), findsOneWidget);
    expect(
      find.descendant(
        of: email,
        matching: find.byIcon(Icons.mail_outline_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: code, matching: find.byIcon(Icons.pin_outlined)),
      findsOneWidget,
    );
    expect(find.text('我已阅读并同意'), findsOneWidget);

    final send = find.byKey(const ValueKey('enterprise-login-email-send'));
    expect(tester.widget<TextButton>(send).onPressed, isNull);
    await tester.enterText(email, 'hr@example.com');
    await tester.pump();
    expect(tester.widget<TextButton>(send).onPressed, isNotNull);

    await tester.ensureVisible(send);
    await tester.tap(send);
    await _settleLogin(tester);
    expect(
      client.authCalls.any(
        (call) =>
            call.path == '/enterprise/auth/email/code' &&
            call.body?['email'] == 'hr@example.com',
      ),
      isTrue,
    );

    final agreement = find.byKey(const ValueKey('enterprise-login-agreement'));
    await tester.tap(agreement);
    await tester.pump();
    expect(tester.widget<Checkbox>(agreement).value, isTrue);

    await tester.enterText(code, '123456');
    final submit = find.byKey(const ValueKey('enterprise-login-submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await _settleLogin(tester);

    expect(
      client.authCalls.any(
        (call) =>
            call.path == '/enterprise/auth/email/login' &&
            call.body?['email'] == 'hr@example.com' &&
            call.body?['emailCode'] == '123456',
      ),
      isTrue,
    );
    expect(find.text('合成工作台：退出'), findsOneWidget);
  });

  testWidgets('邮箱验证码格式错误时保持登录页并提示', (tester) async {
    await _mount(tester, client);
    await tester.tap(find.byKey(const ValueKey('login-mode-email')));
    await _settleLogin(tester);
    await tester.enterText(
      find.byKey(const ValueKey('enterprise-login-email')),
      'hr@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('enterprise-login-email-code')),
      '123',
    );
    await _agree(tester);
    final submit = find.byKey(const ValueKey('enterprise-login-submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await _settleLogin(tester);

    expect(find.text('请输入 6 位邮箱验证码'), findsOneWidget);
    expect(
      client.authCalls.any(
        (call) => call.path == '/enterprise/auth/email/login',
      ),
      isFalse,
    );
  });

  for (final sample in [
    (const Size(320, 640), 1.0, 0.0),
    (const Size(320, 640), 2.0, 0.0),
    (const Size(320, 640), 1.0, 260.0),
    (const Size(360, 800), 1.0, 0.0),
    (const Size(360, 800), 1.0, 280.0),
    (const Size(412, 915), 1.0, 0.0),
    (const Size(440, 979), 1.0, 0.0),
    (const Size(440, 979), 1.3, 0.0),
    (const Size(900, 420), 1.0, 180.0),
  ]) {
    testWidgets('验证码和邮箱UI在 ${sample.$1} 字号 ${sample.$2} 键盘 ${sample.$3} 不溢出', (
      tester,
    ) async {
      client.captchaEnabled = true;
      await _mount(
        tester,
        client,
        size: sample.$1,
        scale: sample.$2,
        keyboard: sample.$3,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('enterprise-login-captcha')),
      );
      await _settleLogin(tester);
      expect(tester.takeException(), isNull);
      final emailTab = find.byKey(const ValueKey('login-mode-email'));
      await tester.ensureVisible(emailTab);
      await tester.tap(emailTab);
      await _settleLogin(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('enterprise-login-email-send')),
      );
      await _settleLogin(tester);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('协议在图形验证码下方，勾选与弹窗仅 UI 不影响登录', (tester) async {
    client.captchaEnabled = true;
    await _mount(tester, client);
    final agreement = find.byKey(const ValueKey('enterprise-login-agreement'));
    final captcha = find.byKey(const ValueKey('enterprise-login-captcha'));
    expect(
      tester.getTopLeft(agreement).dy,
      greaterThan(tester.getTopLeft(captcha).dy),
    );
    expect(tester.widget<Checkbox>(agreement).value, isFalse);
    await tester.ensureVisible(agreement);
    await tester.tap(agreement);
    await _settleLogin(tester);
    expect(tester.widget<Checkbox>(agreement).value, isTrue);
    final requests = client.calls.length;
    for (final entry in [
      ('enterprise-login-user-agreement', '用户协议', '一、协议范围与接受'),
      ('enterprise-login-privacy', '隐私政策', '一、我们收集的信息'),
    ]) {
      final link = find.byKey(ValueKey(entry.$1));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await _settleLogin(tester);
      expect(find.text(entry.$2), findsOneWidget);
      expect(find.text(entry.$3), findsOneWidget);
      expect(find.text('协议内容功能开发中，当前仅展示界面。'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('legal-document-close')));
      await _settleLogin(tester);
    }
    expect(client.calls.length, requests);
    await tester.ensureVisible(agreement);
    await tester.tap(agreement);
    await _settleLogin(tester);
    await _fill(tester);
    await tester.enterText(captcha, '7');
    await _submit(tester);
    await _settleLogin(tester);
    expect(find.text('合成工作台：退出'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(
        key: 'enterprise_remembered_username',
      ),
      isNull,
    );
  });

  testWidgets('协议长文本在小屏大字号下可滚动阅读且不溢出', (tester) async {
    await _mount(tester, client, size: const Size(320, 640), scale: 2);

    for (final entry in [
      ('enterprise-login-user-agreement', '八、协议更新与争议解决'),
      ('enterprise-login-privacy', '八、联系我们'),
    ]) {
      final link = find.byKey(ValueKey(entry.$1));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await _settleLogin(tester);
      expect(tester.takeException(), isNull);

      final content = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(SingleChildScrollView),
      );
      expect(content, findsOneWidget);
      expect(find.text(entry.$2), findsOneWidget);
      await tester.drag(content, const Offset(0, -3000));
      await _settleLogin(tester);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('legal-document-close')));
      await _settleLogin(tester);
    }
  });

  testWidgets('不再展示记住我或回填历史保存账号，登录只保存会话', (tester) async {
    await _mount(
      tester,
      client,
      stored: {'enterprise_remembered_username': 'previous-hr'},
    );
    expect(find.text('记住我'), findsNothing);
    expect(find.text('下次自动填入企业账号'), findsNothing);
    expect(find.byType(Checkbox), findsOneWidget);
    final username = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('enterprise-login-username')),
        matching: find.byType(TextField),
      ),
    );
    expect(username.controller!.text, isEmpty);
    await _fill(tester);
    await _submit(tester);
    await _settleLogin(tester);
    expect(find.text('合成工作台：退出'), findsOneWidget);
    // 旧版本账号记录不读取也不更新，不影响原有登录会话存储。
    expect(await const FlutterSecureStorage().readAll(), {
      'enterprise_remembered_username': 'previous-hr',
      'enterprise_access_token': 'synthetic-session',
    });
  });

  testWidgets('注册入口位于卡片下方，进入企业入驻协议页并可返回登录', (tester) async {
    await _mount(tester, client);
    final register = find.byKey(const ValueKey('enterprise-login-register'));
    expect(find.text('还没有账号？'), findsOneWidget);
    expect(
      tester.getTopLeft(register).dy,
      greaterThan(tester.getBottomLeft(find.byType(Card)).dy),
    );
    final calls = client.calls.length;
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('企业入驻'), findsOneWidget);
    expect(find.text('入驻公告'), findsOneWidget);
    expect(find.text('服务协议'), findsOneWidget);
    expect(find.byKey(const ValueKey('register-primary')), findsOneWidget);
    expect(client.calls.length, calls);
    await tester.tap(find.byKey(const ValueKey('register-back')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('enterprise-login-submit')),
      findsOneWidget,
    );
    expect(client.calls.length, calls);
  });

  testWidgets('点击输入框外部取消焦点并收起键盘，保留已输入内容', (tester) async {
    await _mount(tester, client);

    EditableText editable(Finder field) => tester.widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );

    final username = find.byKey(const ValueKey('enterprise-login-username'));
    await tester.tap(username, kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    await tester.enterText(username, 'synthetic-hr');
    await tester.pumpAndSettle();
    expect(editable(username).focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.text('欢迎回来'), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(editable(username).focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(editable(username).controller.text, 'synthetic-hr');
    expect(client.authCalls, isEmpty);

    await tester.tap(
      find.byKey(const ValueKey('login-mode-email')),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
    final phone = find.byKey(const ValueKey('enterprise-login-email'));
    await tester.tap(phone, kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(editable(phone).focusNode.hasFocus, isTrue);

    await tester.tap(find.text('欢迎回来'), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(editable(phone).focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
