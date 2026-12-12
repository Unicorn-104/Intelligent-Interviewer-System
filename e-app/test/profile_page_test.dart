import 'dart:async';
import 'dart:typed_data';

import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/account_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/account_settings_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/profile_edit_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/settings/settings_pages.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/profile_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/models/profile_view_data.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/profile_edit_dialog.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/profile_home_visuals.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:enterprise_recruiter/features/enterprise/talent/talent_page.dart';
import 'package:enterprise_recruiter/features/enterprise/interview/recording_page.dart';
import 'package:enterprise_recruiter/features/enterprise/schedule/reschedule_review_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeProfileSource extends ProfileDataSource {
  Map<String, dynamic> user = {
    'userId': 17,
    'userName': 'synthetic-account',
    'nickName': '合成招聘经理',
    'phonenumber': '',
    'email': 'synthetic@example.com',
    'sex': '0',
    'remark': '合成招聘说明',
    'dept': {'deptName': '合成研发部'},
    'loginDate': '2026-10-18 10:00:00',
    'loginIp': '192.0.2.10',
  };
  bool loadFails = false,
      saveFails = false,
      settingsFail = false,
      passwordFails = false,
      uploadFails = false;
  int loads = 0, picks = 0, uploads = 0;
  Completer<void>? saveGate, passwordGate;
  Completer<void>? preferencesGate;
  bool preferencesSaveFails = false;
  final saved = <Map<String, Object?>>[], passwords = <(String, String)>[];
  final bindCodes = <String>[], binds = <(String, String)>[];
  bool bindFails = false;
  ProfilePreferences prefs = const ProfilePreferences();
  final prefSaves = <ProfilePreferences>[];
  ProfileAvatar? picked;
  @override
  Future<EnterpriseProfile> loadProfile() async {
    loads++;
    if (loadFails) throw const ApiException('合成网络失败');
    return EnterpriseProfile.fromResponse({
      'data': user,
      'roleGroup': '招聘管理员',
      'postGroup': '招聘经理',
    });
  }

  @override
  Future<void> saveProfile(Map<String, Object?> fields) async {
    saved.add(fields);
    if (saveFails) throw const ApiException('合成邮箱已存在');
    await saveGate?.future;
    user = {...user, ...fields};
  }

  @override
  Future<void> changePassword(String oldPassword, String newPassword) async {
    passwords.add((oldPassword, newPassword));
    if (passwordFails) throw const ApiException('旧密码错误');
    await passwordGate?.future;
  }

  @override
  Future<void> sendBindEmailCode(String email) async {
    bindCodes.add(email);
  }

  @override
  Future<String> bindEmail(String email, String emailCode) async {
    binds.add((email, emailCode));
    if (bindFails) throw const ApiException('该邮箱已被其他账号绑定');
    user['email'] = email;
    return '邮箱绑定成功';
  }

  @override
  Future<ProfilePreferences> loadPreferences(int userId) async {
    if (settingsFail) throw StateError('settings');
    return prefs;
  }

  @override
  Future<void> savePreferences(int userId, ProfilePreferences value) async {
    prefSaves.add(value);
    if (preferencesSaveFails) throw const ApiException('本机设置写入失败');
    await preferencesGate?.future;
    prefs = value;
  }

  @override
  Future<ProfileAvatar?> pickAvatar() async {
    picks++;
    return picked;
  }

  @override
  Future<String> uploadAvatar(ProfileAvatar image) async {
    uploads++;
    if (uploadFails) throw const ApiException('合成上传失败');
    return '/profile/avatar/test.png';
  }
}

Future<void> mountProfile(
  WidgetTester tester,
  FakeProfileSource source, {
  Size size = const Size(430, 1000),
  VoidCallback? logout,
  GlobalKey<AccountPageState>? pageKey,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: AccountPage(
          key: pageKey,
          source: source,
          onLogout: logout ?? () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> profileTap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty &&
      find.byKey(const Key('profile-settings')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('profile-settings')));
    await tester.pumpAndSettle();
  }
  if (target.evaluate().isEmpty && find.text('账号与安全中心').evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('profile-tab-0')));
    await tester.pumpAndSettle();
  }
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      350,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> profileEnter(WidgetTester tester, String key, String value) async {
  final field = find.byKey(Key(key));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

/// 在个人资料列表中点击某一行，进入独立编辑页。
Future<void> openField(WidgetTester tester, String rowKey) async {
  await profileTap(tester, find.byKey(Key(rowKey)));
  expect(find.byKey(const Key('profile-field-input')), findsOneWidget);
}

/// 在独立编辑页输入文本但不提交。
Future<void> fieldEnter(WidgetTester tester, String value) async {
  await tester.enterText(find.byKey(const Key('profile-field-input')), value);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

/// 点击独立编辑页右上角「完成」。
Future<void> fieldDone(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('profile-field-done')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('企业管理移到我的名片下方，齿轮仅保留个人设置', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    expect(find.text('我的'), findsOneWidget);
    expect(find.byKey(const Key('profile-business-card')), findsOneWidget);
    expect(find.byKey(const Key('profile-tab-1')), findsNothing);
    expect(find.byKey(const Key('profile-tab-2')), findsNothing);
    expect(find.text('账号与安全'), findsNothing);
    expect(find.text('最近登录'), findsNothing);
    expect(find.byKey(const Key('profile-enterprise-settings')), findsNothing);
    expect(find.text('企业管理'), findsOneWidget);
    expect(find.byKey(const Key('profile-logout')), findsNothing);
    await profileTap(tester, find.byKey(const Key('profile-settings')));
    expect(find.byType(AccountSettingsPage), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.byKey(const Key('profile-tab-1')), findsOneWidget);
    expect(find.byKey(const Key('profile-tab-2')), findsOneWidget);
    expect(find.text('账号与安全中心'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('profile-settings-scroll')),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    expect(find.text('企业设置'), findsNothing);
    expect(find.byKey(const Key('profile-enterprise-settings')), findsNothing);
    expect(source.prefSaves, isEmpty);
    expect(source.saved, isEmpty);
    await tester.tap(find.byKey(const Key('profile-settings-back')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountSettingsPage), findsNothing);
    expect(find.byKey(const Key('profile-business-card')), findsOneWidget);
    expect(find.text('账号与安全'), findsNothing);
  });

  testWidgets('账号与安全仅保留四项，绑定邮箱需验证码，未实现项进入占位页', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-tab-0')));
    expect(find.byType(AccountSecurityPage), findsOneWidget);
    for (final label in ['修改密码', '登录过的设备', '绑定邮箱', '登录验证']) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in ['联系手机号', '联系邮箱', '双重验证', '绑定微信']) {
      expect(find.text(label), findsNothing);
    }
    expect(find.text('sy***@example.com'), findsOneWidget);
    await profileTap(tester, find.text('登录过的设备'));
    expect(find.text('登录设备管理功能开发中'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await profileTap(tester, find.text('绑定邮箱'));
    expect(find.byKey(const Key('bind-email-input')), findsOneWidget);
    expect(find.byKey(const Key('bind-email-send')), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('bind-email-send')));
    expect(source.bindCodes, ['synthetic@example.com']);
    await tester.enterText(find.byKey(const Key('bind-email-code')), '123456');
    source.bindFails = true;
    await profileTap(tester, find.byKey(const Key('bind-email-submit')));
    expect(source.binds, [('synthetic@example.com', '123456')]);
    expect(find.byKey(const Key('bind-email-error')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await profileTap(tester, find.text('登录验证'));
    expect(find.text('登录验证功能开发中'), findsOneWidget);
    expect(source.saved, isEmpty);
  });

  testWidgets('我的用浅蓝资料区和右侧箭头编辑，敏感字段不展示且取消不保存', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    expect(find.text('基本信息'), findsNothing);
    expect(find.text('个人资料'), findsOneWidget);
    expect(find.text('账号安全'), findsNothing);
    expect(find.text('通知偏好'), findsNothing);
    expect(find.byKey(const Key('profile-settings')), findsOneWidget);
    expect(find.text('synthetic@example.com'), findsNothing);
    expect(find.text('登录账号：synthetic-account'), findsNothing);
    expect(find.text('合成招聘说明'), findsNothing);
    final card = find.byKey(const Key('profile-business-card'));
    expect(find.byType(ProfileHomeBackdrop), findsOneWidget);
    final frame = tester.widget<Material>(
      find.byKey(const Key('profile-card-frame')),
    );
    expect(frame.color, AppColors.canvas);
    expect(frame.elevation, 0);
    final shape = frame.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(20));
    expect(shape.side, BorderSide.none);
    await profileTap(tester, card);
    expect(find.byType(ProfileEditPage), findsOneWidget);
    expect(find.byType(ProfilePasswordDialog), findsNothing);
    expect(find.text('基本资料'), findsNothing);
    expect(find.text('设置名字'), findsNothing);
    expect(find.text('签名'), findsNothing);
    expect(find.byKey(const Key('profile-edit-remark')), findsNothing);
    // 微信式分组行：右值直接展示，敏感字段进入子页才出现。
    expect(find.text('synthetic@example.com'), findsOneWidget);
    expect(find.text('synthetic-account'), findsOneWidget);
    expect(find.text('合成研发部'), findsOneWidget);
    await openField(tester, 'profile-edit-nickName');
    expect(find.text('设置名字'), findsOneWidget);
    await fieldEnter(tester, '不保存的名称');
    await profileTap(tester, find.byKey(const Key('profile-field-back')));
    expect(source.saved, isEmpty);
    expect(find.byType(ProfileEditPage), findsOneWidget);
    expect(find.text('合成招聘经理'), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-edit-back')));
    expect(source.saved, isEmpty);
    expect(source.loads, 1);
    expect(
      tester.widget<Text>(find.byKey(const Key('profile-display-name'))).data,
      '合成招聘经理',
    );
  });

  testWidgets('通知开关即开即存，写入失败回滚且可重试', (tester) async {
    final source = FakeProfileSource()..preferencesSaveFails = true;
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-tab-2')));
    await profileTap(tester, find.byKey(const Key('profile-notice-interview')));
    expect(find.text('保存失败，请重试'), findsOneWidget);
    expect(source.prefs.notices['interview'], isTrue);
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('profile-notice-interview')),
          )
          .value,
      isTrue,
    );
    source.preferencesSaveFails = false;
    await profileTap(tester, find.byKey(const Key('profile-notice-interview')));
    expect(source.prefs.notices['interview'], isFalse);
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('profile-notice-interview')),
          )
          .value,
      isFalse,
    );
    expect(find.byKey(const Key('profile-preferences-save')), findsNothing);
    expect(find.text('通知设置'), findsNothing);
  });

  testWidgets('我的展示名片，齿轮进入设置分区且切换不写接口', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    expect(find.text('合成招聘经理'), findsWidgets);
    expect(find.text('招聘管理员'), findsNothing);
    expect(find.textContaining('招聘经理 · 合成研发部'), findsNothing);
    await profileTap(tester, find.byKey(const Key('profile-tab-1')));
    expect(find.text('偏好面试时长'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await profileTap(tester, find.byKey(const Key('profile-tab-2')));
    expect(find.byKey(const Key('profile-notice-interview')), findsOneWidget);
    expect(source.saved, isEmpty);
    expect(source.prefSaves, isEmpty);
    expect(source.loads, 1);
  });
  testWidgets('独立编辑页取消不保存，成功保存刷新名片；保存中阻止重复点击', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    await openField(tester, 'profile-edit-nickName');
    await fieldEnter(tester, '取消的昵称');
    await profileTap(tester, find.byKey(const Key('profile-field-back')));
    expect(source.saved, isEmpty);
    expect(find.text('取消的昵称'), findsNothing);
    await openField(tester, 'profile-edit-nickName');
    await fieldEnter(tester, '修改后的合成昵称');
    source.saveGate = Completer<void>();
    await tester.tap(find.byKey(const Key('profile-field-done')));
    await tester.pump();
    expect(source.saved, hasLength(1));
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('profile-field-done')))
          .onPressed,
      isNull,
    );
    expect(source.saved.single.containsKey('deptId'), isFalse);
    expect(source.saved.single['remark'], '合成招聘说明');
    source.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-field-input')), findsNothing);
    expect(find.text('修改后的合成昵称'), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-edit-back')));
    expect(find.byType(ProfileEditPage), findsNothing);
    expect(source.loads, 2);
    expect(
      tester.widget<Text>(find.byKey(const Key('profile-display-name'))).data,
      '修改后的合成昵称',
    );
    expect(source.saved.single.containsKey('deptId'), isFalse);
  });
  testWidgets('资料字段校验及服务端拒绝保留表单，不假报保存成功', (tester) async {
    final source = FakeProfileSource()..saveFails = true;
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    await openField(tester, 'profile-edit-nickName');
    await fieldEnter(tester, '');
    await fieldDone(tester);
    expect(find.text('请填写姓名或昵称'), findsOneWidget);
    expect(source.saved, isEmpty);
    await fieldEnter(tester, '合成新昵称');
    await fieldDone(tester);
    expect(find.text('合成邮箱已存在'), findsOneWidget);
    expect(find.byKey(const Key('profile-field-input')), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-field-back')));
    await profileTap(tester, find.byKey(const Key('profile-edit-email')));
    expect(find.byKey(const Key('bind-email-input')), findsOneWidget);
    expect(find.text('绑定邮箱'), findsWidgets);
    expect(source.saved, hasLength(1));
    await profileTap(tester, find.byKey(const Key('bind-email-back')));
    expect(source.loads, 1);
  });
  testWidgets('性别页参考微信设置性别，勾选后点完成才保存', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    await profileTap(tester, find.byKey(const Key('profile-edit-sex')));
    expect(find.text('设置性别'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('profile-sex-option-0')),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('profile-sex-option-1')),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('profile-sex-option-1')));
    await tester.pumpAndSettle();
    expect(source.saved, isEmpty);
    await tester.tap(find.byKey(const Key('profile-sex-done')));
    await tester.pumpAndSettle();
    expect(source.saved, hasLength(1));
    expect(source.saved.single['sex'], '1');
    expect(find.text('女'), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-edit-back')));
    expect(source.loads, 2);
  });

  testWidgets('单项编辑页字数与输入框同一行并随输入更新', (tester) async {
    await mountProfile(tester, FakeProfileSource());
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    await openField(tester, 'profile-edit-nickName');
    final counter = find.byKey(const Key('profile-field-counter'));
    final field = find.byKey(const Key('profile-field-input'));
    expect(find.text('6/30'), findsOneWidget);
    final fieldRect = tester.getRect(field);
    final counterRect = tester.getRect(counter);
    expect(counterRect.top, greaterThanOrEqualTo(fieldRect.top));
    expect(counterRect.bottom, lessThanOrEqualTo(fieldRect.bottom));
    expect(counterRect.left, greaterThan(fieldRect.left));
    await fieldEnter(tester, '栖梧招聘官');
    expect(find.text('5/30'), findsOneWidget);
  });

  testWidgets('资料行取值贴紧右侧，箭头固定在行尾', (tester) async {
    await mountProfile(tester, FakeProfileSource());
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    for (final key in ['profile-edit-nickName', 'profile-edit-sex']) {
      final row = find.byKey(Key(key));
      final chevron = find.descendant(
        of: row,
        matching: find.byIcon(Icons.arrow_forward_ios_rounded),
      );
      final value = find.descendant(of: row, matching: find.byType(Text)).last;
      expect(tester.getTopLeft(chevron).dx, greaterThan(380));
      expect(
        tester.getTopLeft(chevron).dx - tester.getTopRight(value).dx,
        lessThanOrEqualTo(10),
      );
    }
  });

  testWidgets('身份信息只读展示，不带箭头也不触发编辑', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    for (final label in ['登录账号', '所属部门', '职务', '角色']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('synthetic-account'), findsOneWidget);
    expect(find.text('招聘管理员'), findsOneWidget);
    final row = find.ancestor(
      of: find.text('登录账号'),
      matching: find.byType(InkWell),
    );
    expect(row, findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.arrow_forward_ios_rounded),
      ),
      findsNothing,
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-field-input')), findsNothing);
    expect(source.saved, isEmpty);
  });

  testWidgets('修改密码验证确认一致，失败可重试，成功沿用现有会话', (tester) async {
    final source = FakeProfileSource()..passwordFails = true;
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-change-password')));
    await profileEnter(tester, 'profile-password-old', 'syntheticOld6');
    await profileEnter(tester, 'profile-password-new', 'syntheticNew6');
    await profileEnter(tester, 'profile-password-confirm', 'mismatch');
    await profileTap(tester, find.byKey(const Key('profile-password-save')));
    expect(find.text('两次新密码不一致'), findsOneWidget);
    expect(source.passwords, isEmpty);
    await profileEnter(tester, 'profile-password-confirm', 'syntheticNew6');
    await profileTap(tester, find.byKey(const Key('profile-password-save')));
    expect(find.text('旧密码错误'), findsOneWidget);
    source.passwordFails = false;
    await profileTap(tester, find.byKey(const Key('profile-password-save')));
    expect(source.passwords, hasLength(2));
    expect(source.loads, 1);
    expect(find.byType(ProfilePasswordDialog), findsNothing);
    expect(find.byType(ChangePasswordPage), findsNothing);
  });
  testWidgets('个人资料编辑页进入不自动聚焦，点击输入框才聚焦且点击外部收起', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-business-card')));
    await openField(tester, 'profile-edit-nickName');
    final field = find.byKey(const Key('profile-field-input'));
    final decoration = tester.widget<TextField>(field).decoration;
    expect(decoration?.enabledBorder, InputBorder.none);
    expect(decoration?.focusedBorder, InputBorder.none);
    EditableText editable() => tester.widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    expect(editable().focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(editable().focusNode.hasFocus, isTrue);
    await tester.tapAt(const Offset(200, 700));
    await tester.pumpAndSettle();
    expect(editable().focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('通知偏好保存后重新进入可回读，切换偏好不会覆盖其他选项', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-tab-2')));
    await profileTap(tester, find.byKey(const Key('profile-notice-interview')));
    expect(source.prefSaves, hasLength(1));
    expect(source.prefs.notices['interview'], isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await profileTap(tester, find.byKey(const Key('profile-tab-1')));
    await profileTap(tester, find.byKey(const Key('profile-pref-duration')));
    final duration = find.byKey(const Key('profile-duration-input'));
    expect(duration, findsOneWidget);
    final durationDecoration = tester.widget<TextField>(duration).decoration;
    expect(durationDecoration?.enabledBorder, InputBorder.none);
    expect(durationDecoration?.focusedBorder, InputBorder.none);
    EditableText durationInput() => tester.widget<EditableText>(
      find.descendant(of: duration, matching: find.byType(EditableText)),
    );
    expect(durationInput().focusNode.hasFocus, isFalse);
    await tester.tap(duration);
    await tester.pumpAndSettle();
    expect(durationInput().focusNode.hasFocus, isTrue);
    await tester.tapAt(const Offset(200, 800));
    await tester.pumpAndSettle();
    expect(durationInput().focusNode.hasFocus, isFalse);
    await tester.enterText(
      find.byKey(const Key('profile-duration-input')),
      '4',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-duration-input')), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('profile-duration-done')))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('profile-duration-input')),
      '60',
    );
    tester.testTextInput.hide();
    await profileTap(tester, find.byKey(const Key('profile-duration-done')));
    expect(source.prefs.duration, 60);
    expect(source.prefs.notices['interview'], isFalse);
    expect(find.byKey(const Key('profile-preferences-save')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-tab-2')));
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('profile-notice-interview')),
          )
          .value,
      isFalse,
    );
  });
  testWidgets('名片进入编辑页更换头像，取消选图不上传，失败可重试，返回刷新名片', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    expect(find.byKey(const Key('profile-avatar')), findsNothing);
    await profileTap(tester, find.byKey(const Key('profile-business-card')));
    expect(find.byType(ProfileEditPage), findsOneWidget);
    expect(find.text('个人资料'), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-avatar')));
    expect(find.text('头像'), findsOneWidget);
    expect(find.byKey(const Key('avatar-preview-more')), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('avatar-preview-more')));
    expect(find.byKey(const Key('avatar-action-camera')), findsOneWidget);
    expect(find.byKey(const Key('avatar-action-gallery')), findsOneWidget);
    expect(find.byKey(const Key('avatar-action-save')), findsNothing);
    await profileTap(tester, find.byKey(const Key('avatar-action-gallery')));
    expect(source.picks, 1);
    expect(source.uploads, 0);
    source.picked = ProfileAvatar(
      name: 'synthetic.png',
      bytes: Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
    );
    source.uploadFails = true;
    await profileTap(tester, find.byKey(const Key('avatar-preview-more')));
    await profileTap(tester, find.byKey(const Key('avatar-action-gallery')));
    expect(find.text('合成上传失败'), findsOneWidget);
    expect(source.loads, 1);
    source.uploadFails = false;
    await profileTap(tester, find.byKey(const Key('avatar-preview-more')));
    await profileTap(tester, find.byKey(const Key('avatar-action-gallery')));
    expect(source.uploads, 2);
    expect(source.loads, 1);
    await profileTap(tester, find.byKey(const Key('avatar-preview-more')));
    await tester.tap(find.byKey(const Key('avatar-action-cancel')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileEditPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(source.loads, 2);
    expect(source.saved, isEmpty);
    expect(source.user['nickName'], '合成招聘经理');
    expect(find.byType(ProfileEditPage), findsNothing);
  });
  testWidgets('错误可重试，外部reload读取最新资料，退出须用户确认', (tester) async {
    final source = FakeProfileSource()..loadFails = true;
    var logout = 0;
    final key = GlobalKey<AccountPageState>();
    await mountProfile(tester, source, pageKey: key, logout: () => logout++);
    expect(find.text('合成网络失败'), findsOneWidget);
    source.loadFails = false;
    await profileTap(tester, find.text('重试'));
    source.user['nickName'] = '刷新后的合成昵称';
    await key.currentState!.reload();
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('profile-display-name'))).data,
      '刷新后的合成昵称',
    );
    await profileTap(tester, find.byKey(const Key('profile-logout')));
    expect(logout, 0);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await profileTap(tester, find.byKey(const Key('profile-logout')));
    await tester.tap(find.byKey(const Key('profile-logout-confirm')));
    await tester.pumpAndSettle();
    expect(logout, 1);
  });
  testWidgets('本机设置读取失败不阻断个人资料，也不允许覆盖坏数据', (tester) async {
    final source = FakeProfileSource()..settingsFail = true;
    await mountProfile(tester, source);
    expect(find.text('基本信息'), findsNothing);
    expect(find.byKey(const Key('profile-business-card')), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-tab-1')));
    expect(find.text('本机设置读取失败，请重试'), findsOneWidget);
    expect(find.byKey(const Key('profile-pref-duration')), findsNothing);
    source.settingsFail = false;
    source.prefs = const ProfilePreferences(duration: 60);
    await profileTap(tester, find.text('重新读取设置'));
    expect(find.byKey(const Key('profile-pref-duration')), findsOneWidget);
    expect(find.text('60 分钟'), findsOneWidget);
  });
  testWidgets('设置首页是纵向分类，未接入能力明确提示且不写数据', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    await profileTap(tester, find.byKey(const Key('profile-settings')));
    for (final label in ['账号与安全中心', '通知与提醒', '隐私保护', '通用设置', '消息设置']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('最近登录'), findsNothing);
    await profileTap(tester, find.text('隐私保护'));
    expect(find.text('隐私保护功能开发中'), findsOneWidget);
    expect(source.saved, isEmpty);
    expect(source.prefSaves, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await profileTap(tester, find.byKey(const Key('profile-tab-0')));
    expect(find.byKey(const Key('profile-change-password')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('账号与安全中心'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AccountSettingsPage), findsNothing);
  });

  testWidgets('首页去掉重复快捷入口，四个企业管理入口紧接资料区且各保留一次', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    expect(find.text('个人资料'), findsOneWidget);
    expect(find.text('账号安全'), findsNothing);
    expect(find.text('通知偏好'), findsNothing);
    final card = find.byKey(const Key('profile-business-card'));
    final management = find.byKey(const Key('profile-enterprise-management'));
    expect(management, findsOneWidget);
    expect(
      tester.getTopLeft(management).dy - tester.getBottomLeft(card).dy,
      inInclusiveRange(0, 20),
    );
    for (final name in ['部门管理', '招聘团队', '通知模板', '集成配置']) {
      expect(find.byKey(ValueKey('profile-management-$name')), findsOneWidget);
    }
    expect(find.text('Web 端查看'), findsNothing);
    expect(find.textContaining('条记录'), findsNothing);
    await profileTap(tester, find.byKey(const Key('profile-edit')));
    expect(find.byType(ProfileEditPage), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-edit-back')));
    await profileTap(tester, find.byKey(const Key('profile-settings')));
    expect(find.text('账号与安全中心'), findsOneWidget);
    await profileTap(tester, find.byKey(const Key('profile-tab-2')));
    expect(find.byKey(const Key('profile-notice-interview')), findsOneWidget);
    expect(source.prefSaves, isEmpty);
    expect(source.saved, isEmpty);
  });

  testWidgets('我的招聘工具一排展示迁移入口，人才库、录播及审批均不标演示', (tester) async {
    final source = FakeProfileSource();
    await mountProfile(tester, source);
    for (final (label, pageType, demo) in [
      ('人才库', TalentPage, false),
      ('录播', RecordingPage, false),
      ('改期审批', RescheduleReviewPage, false),
    ]) {
      final entry = find.byKey(ValueKey('profile-tool-$label'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: entry, matching: find.text('演示数据')),
        demo ? findsOneWidget : findsNothing,
      );
      await tester.tap(entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();
      expect(find.byType(pageType), findsOneWidget);
      if (label == '人才库') {
        expect(
          tester.widget<TalentPage>(find.byType(TalentPage)).discovery,
          isTrue,
        );
      }
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('profile-tool-$label')), findsOneWidget);
    }
    expect(source.saved, isEmpty);
    expect(source.prefSaves, isEmpty);
  });

  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets('企业管理四项在宽度$width下横向同排且依次排列', (tester) async {
      await mountProfile(tester, FakeProfileSource(), size: Size(width, 1000));
      expect(find.byKey(const Key('profile-management-row')), findsOneWidget);
      final entries = [
        for (final name in ['部门管理', '招聘团队', '通知模板', '集成配置'])
          find.byKey(ValueKey('profile-management-$name')),
      ];
      final firstTop = tester.getTopLeft(entries.first).dy;
      var previousRight = 0.0;
      for (final entry in entries) {
        final left = tester.getTopLeft(entry);
        final right = tester.getTopRight(entry);
        expect(left.dy, closeTo(firstTop, .01));
        expect(left.dx, greaterThanOrEqualTo(previousRight));
        expect(right.dx, lessThanOrEqualTo(width));
        previousRight = right.dx;
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('320dp大字号个人中心与设置分类可滚动且不溢出', (tester) async {
    await mountProfile(tester, FakeProfileSource(), size: const Size(320, 700));
    final context = tester.element(find.byType(AccountPage));
    final widget = MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(2)),
      child: AccountPage(source: FakeProfileSource(), onLogout: () {}),
    );
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: widget));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await profileTap(tester, find.byKey(const Key('profile-settings')));
    await tester.scrollUntilVisible(
      find.text('关于智能面试官'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('关于智能面试官').hitTestable(), findsOneWidget);
    expect(find.text('无障碍使用'), findsNothing);
    expect(find.text('个人信息清单'), findsNothing);
    expect(find.text('第三方共享清单'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 700), const Size(900, 420)]) {
    testWidgets('我的和独立编辑页在 $size 与键盘场景下无溢出', (tester) async {
      await mountProfile(tester, FakeProfileSource(), size: size);
      expect(tester.takeException(), isNull);
      for (final name in ['部门管理', '招聘团队', '通知模板', '集成配置']) {
        final entry = find.byKey(ValueKey('profile-management-$name'));
        await tester.scrollUntilVisible(
          entry,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        expect(entry.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const Key('profile-scroll')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await profileTap(tester, find.byKey(const Key('profile-edit')));
      tester.view.viewInsets = FakeViewPadding(
        bottom: size.height < 500 ? 120 : 260,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await profileTap(tester, find.byKey(const Key('profile-edit-back')));
      expect(find.byType(ProfileEditPage), findsNothing);
      await profileTap(tester, find.byKey(const Key('profile-tab-2')));
      expect(find.byType(PreferencesSettingsPage), findsOneWidget);
      expect(find.byKey(const Key('profile-notice-interview')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
