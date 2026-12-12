import 'dart:convert';

import 'package:enterprise_recruiter/features/enterprise/profile/data/company_logo.dart';
import 'package:enterprise_recruiter/features/enterprise/register/data/enterprise_register_api.dart';
import 'package:enterprise_recruiter/features/enterprise/register/enterprise_register_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAADklEQVR4nGP4DwYMEAoAU7oL9ZisIGcAAAAASUVORK5CYII=';

CompanyLogo _license() =>
    CompanyLogo(name: 'license.png', bytes: base64Decode(_pngBase64));

class _Host extends StatelessWidget {
  const _Host({required this.page});

  final Widget page;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        key: const Key('open-register'),
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
        child: const Text('打开注册'),
      ),
    ),
  );
}

Future<void> _openRegister(
  WidgetTester tester, {
  Size size = const Size(420, 900),
  double scale = 1,
  Future<RegisterCaptcha> Function()? loadCaptcha,
  Future<CompanyLogo?> Function()? pickLicense,
  RegisterSubmit? submit,
  Future<void> Function(String email)? sendEmailCode,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: _Host(
          page: EnterpriseRegisterPage(
            loadCaptcha:
                loadCaptcha ??
                () async => const RegisterCaptcha(enabled: false),
            pickLicense: pickLicense,
            submit: submit,
            sendEmailCode: sendEmailCode,
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open-register')));
  await tester.pumpAndSettle();
}

Future<void> _advanceAgreement(WidgetTester tester) async {
  for (var second = 0; second < 5; second++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pump();
}

Future<void> _tapPrimary(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('register-primary')));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  final field = find.byKey(key);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

FilledButton _primary(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('register-primary')));

void main() {
  testWidgets('公告页固定停留5秒，期间不可点击或滑动跳过', (tester) async {
    await _openRegister(tester);
    expect(find.text('企业入驻'), findsOneWidget);
    expect(find.text('入驻公告'), findsOneWidget);
    expect(find.text('服务协议'), findsOneWidget);
    expect(find.text('请阅读 5 s'), findsOneWidget);
    expect(_primary(tester).onPressed, isNull);

    await tester.drag(
      find.byKey(const Key('register-agreement-page')),
      const Offset(-420, 0),
    );
    await tester.pump();
    expect(
      find.byKey(const Key('register-company-page')).hitTestable(),
      findsNothing,
    );

    for (var second = 0; second < 4; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('请阅读 1 s'), findsOneWidget);
    expect(_primary(tester).onPressed, isNull);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('同意并继续'), findsOneWidget);
    expect(_primary(tester).onPressed, isNotNull);

    await _tapPrimary(tester);
    expect(
      find.byKey(const Key('register-company-page')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('企业信息页校验必填并禁止跳步', (tester) async {
    await _openRegister(tester);
    await _advanceAgreement(tester);
    await _tapPrimary(tester);

    await _tapPrimary(tester);
    expect(find.text('请输入企业名称'), findsOneWidget);
    expect(
      find.byKey(const Key('register-qualification-page')).hitTestable(),
      findsNothing,
    );

    await _enter(tester, const Key('register-company-name'), '  杭州合成科技有限公司  ');
    await _tapPrimary(tester);
    expect(
      find.byKey(const Key('register-qualification-page')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('资质仅本地预览，最后一步才提交图片与完整注册参数', (tester) async {
    var captchaLoads = 0;
    var pickCount = 0;
    String? codeSentTo;
    Map<String, Object?>? submitted;
    CompanyLogo? submittedLicense;

    await _openRegister(
      tester,
      loadCaptcha: () async {
        captchaLoads++;
        return const RegisterCaptcha(enabled: false);
      },
      pickLicense: () async {
        pickCount++;
        return _license();
      },
      submit: (body, license) async {
        submitted = body;
        submittedLicense = license;
      },
      sendEmailCode: (email) async => codeSentTo = email,
    );
    await _advanceAgreement(tester);
    await _tapPrimary(tester);
    await _enter(tester, const Key('register-company-name'), '杭州合成科技有限公司');
    await _enter(
      tester,
      const Key('register-credit-code'),
      '91330100TEST000001',
    );
    await _enter(tester, const Key('register-address'), '杭州市西湖区文三路 90 号');
    await _enter(tester, const Key('register-city'), '杭州');
    await _tapPrimary(tester);

    expect(
      find.byKey(const Key('register-qualification-page')).hitTestable(),
      findsOneWidget,
    );
    expect(_primary(tester).onPressed, isNull);
    await tester.tap(find.byKey(const Key('register-license-upload')));
    await tester.pumpAndSettle();
    expect(find.text('从手机相册选择'), findsOneWidget);
    await tester.tap(find.byKey(const Key('register-license-gallery')));
    await tester.pumpAndSettle();
    expect(pickCount, 1);
    expect(submitted, isNull);
    expect(find.byKey(const Key('register-license-change')), findsOneWidget);
    expect(_primary(tester).onPressed, isNotNull);

    await _tapPrimary(tester);
    expect(
      find.byKey(const Key('register-account-page')).hitTestable(),
      findsOneWidget,
    );
    expect(captchaLoads, 1);

    await _enter(tester, const Key('register-contact-name'), '张合成');
    await _enter(tester, const Key('register-phone'), '13800000000');
    await _enter(tester, const Key('register-email'), 'hr@example.com');
    await tester.pump();
    expect(find.byKey(const Key('register-email-code')), findsOneWidget);
    await _tapPrimary(tester);
    expect(find.text('请输入 6 位邮箱验证码'), findsOneWidget);
    expect(submitted, isNull);
    await tester.tap(find.byKey(const Key('register-email-code-send')));
    await tester.pump();
    expect(codeSentTo, 'hr@example.com');
    await _enter(tester, const Key('register-email-code'), '123456');
    await _enter(tester, const Key('register-username'), 'synthetic-hr');
    await _enter(tester, const Key('register-password'), 'abcde');
    await _enter(tester, const Key('register-confirm-password'), 'abcdef');
    await _tapPrimary(tester);
    expect(find.text('两次输入的密码不一致'), findsOneWidget);
    expect(submitted, isNull);

    await _enter(tester, const Key('register-confirm-password'), 'abcde');
    await _tapPrimary(tester);
    expect(find.byKey(const Key('register-success')), findsOneWidget);
    expect(find.text('入驻申请已提交'), findsOneWidget);
    expect(submitted, {
      'companyName': '杭州合成科技有限公司',
      'creditCode': '91330100TEST000001',
      'industry': '',
      'city': '杭州',
      'companySize': '',
      'address': '杭州市西湖区文三路 90 号',
      'contactName': '张合成',
      'phone': '13800000000',
      'email': 'hr@example.com',
      'emailCode': '123456',
      'username': 'synthetic-hr',
      'password': 'abcde',
      'clientType': 'eapp',
    });
    expect(submittedLicense?.name, 'license.png');
    expect(submittedLicense?.bytes, orderedEquals(_license().bytes));

    await tester.tap(find.byKey(const Key('register-success-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-register')), findsOneWidget);
  });

  testWidgets('验证码加载失败时禁止提交，重试成功后恢复', (tester) async {
    var fail = true;
    var loads = 0;
    var submits = 0;
    await _openRegister(
      tester,
      loadCaptcha: () async {
        loads++;
        if (fail) throw Exception('synthetic');
        return const RegisterCaptcha(enabled: false);
      },
      pickLicense: () async => _license(),
      submit: (_, _) async => submits++,
    );
    await _advanceAgreement(tester);
    await _tapPrimary(tester);
    await _enter(tester, const Key('register-company-name'), '合成企业');
    await _tapPrimary(tester);
    await tester.tap(find.byKey(const Key('register-license-upload')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('register-license-gallery')));
    await tester.pumpAndSettle();
    await _tapPrimary(tester);

    expect(find.text('验证码加载失败，请重试'), findsOneWidget);
    expect(_primary(tester).onPressed, isNull);
    expect(submits, 0);

    fail = false;
    await tester.tap(find.byKey(const Key('register-captcha-retry')));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(find.text('验证码加载失败，请重试'), findsNothing);
    expect(_primary(tester).onPressed, isNotNull);
  });

  testWidgets('账号页填写邮箱后在小屏大字号下显示验证码且不溢出', (tester) async {
    await _openRegister(
      tester,
      size: const Size(320, 640),
      scale: 2,
      pickLicense: () async => _license(),
      sendEmailCode: (_) async {},
    );
    await _advanceAgreement(tester);
    await _tapPrimary(tester);
    await _enter(tester, const Key('register-company-name'), '合成企业');
    await _tapPrimary(tester);
    await tester.tap(find.byKey(const Key('register-license-upload')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('register-license-gallery')));
    await tester.pumpAndSettle();
    await _tapPrimary(tester);

    await _enter(tester, const Key('register-email'), 'hr@example.com');
    await tester.ensureVisible(find.byKey(const Key('register-email-code')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('register-email-code-send')).hitTestable(),
      findsOneWidget,
    );
  });

  for (final sample in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(900, 420), 1.0),
  ]) {
    testWidgets('注册协议与企业信息在 ${sample.$1} 字号 ${sample.$2} 不溢出', (tester) async {
      await _openRegister(tester, size: sample.$1, scale: sample.$2);
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('register-primary')).hitTestable(),
        findsOneWidget,
      );
      await _advanceAgreement(tester);
      await _tapPrimary(tester);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(const Key('register-company-name')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('register-primary')).hitTestable(),
        findsOneWidget,
      );
    });
  }
}
