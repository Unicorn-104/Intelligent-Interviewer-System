import 'dart:convert';
import 'dart:typed_data';

import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/company_info_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/company_cities.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/company_logo.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> companyJson() => {
  'id': 2,
  'name': '测试企业',
  'industry': '互联网',
  'size': '100-499人',
  'city': '杭州',
  'address': '西湖区',
  'website': 'https://example.com',
  'intro': '专注招聘的企业',
  'logoUrl': '',
  'verifyStatus': 1,
  'status': 1,
};

final _onePixelPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  ),
);

Future<void> pumpPage(
  WidgetTester tester, {
  Future<Map<String, dynamic>> Function()? load,
  Future<Map<String, dynamic>> Function(Map<String, Object?> body)? save,
  Future<CompanyLogo?> Function()? pickLogo,
  Future<String> Function(CompanyLogo logo)? uploadLogo,
  Future<CompanyLogo?> Function()? pickLicense,
  Future<String> Function(CompanyLogo image)? uploadLicense,
  Size size = const Size(430, 1000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: CompanyInfoPage(
        load: load ?? () async => companyJson(),
        save: save,
        pickLogo: pickLogo,
        uploadLogo: uploadLogo,
        pickLicense: pickLicense,
        uploadLicense: uploadLicense,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('内置城市目录覆盖常用城市并支持拼音搜索', () {
    expect(companyCities.length, greaterThan(800));
    expect(
      searchCompanyCities('hangzhou').any((city) => city.name == '杭州'),
      isTrue,
    );
    expect(searchCompanyCities('上海').any((city) => city.name == '上海'), isTrue);
    expect(parseCompanyCities('杭州、上海, 北京 广州'), ['杭州', '上海', '北京', '广州']);
  });

  testWidgets('分组列表展示企业对外资料与只读认证状态', (tester) async {
    await pumpPage(tester);
    expect(find.text('企业信息'), findsOneWidget);
    expect(find.byKey(const Key('company-info-logo')), findsOneWidget);
    expect(find.byKey(const Key('company-info-name')), findsOneWidget);
    expect(find.text('测试企业'), findsOneWidget);
    expect(find.text('互联网'), findsOneWidget);
    expect(find.text('100-499人'), findsOneWidget);
    expect(find.text('杭州'), findsOneWidget);
    expect(find.text('西湖区'), findsOneWidget);
    expect(find.text('https://example.com'), findsOneWidget);
    expect(find.text('专注招聘的企业'), findsOneWidget);
    expect(tester.widget<Text>(find.text('专注招聘的企业')).maxLines, 1);
    expect(find.text('已认证'), findsOneWidget);
    expect(find.text('求职者可见'), findsOneWidget);
    expect(find.text('公司头像'), findsOneWidget);
  });

  testWidgets('企业信息可打开求职者视角预览', (tester) async {
    const intro =
        '云智科技是一家专注于企业级 SaaS 与智能招聘系统研发的高新技术企业，'
        '致力于用 AI 提升招聘效率，产品覆盖简历解析、智能面试、人才库管理等模块。';
    final info = {
      ...companyJson(),
      'name': '杭州云智科技有限公司',
      'industry': '互联网/软件服务',
      'city': '杭州、上海',
      'address': '杭州市西湖区文三路 90 号东部软件园 6 幢 3 层',
      'website': 'https://www.yunzhi-tech.com',
      'intro': intro,
    };
    await pumpPage(tester, load: () async => info);
    await tester.tap(find.byKey(const Key('company-info-preview')));
    await tester.pumpAndSettle();

    expect(find.text('企业信息预览'), findsOneWidget);
    expect(find.byKey(const Key('company-preview-card')), findsOneWidget);
    expect(find.text('杭州云智科技有限公司'), findsOneWidget);
    expect(find.text('已认证'), findsOneWidget);
    expect(find.text('求职者可见'), findsOneWidget);
    expect(find.text('互联网/软件服务'), findsOneWidget);
    expect(find.text('杭州、上海'), findsOneWidget);
    expect(find.text('https://www.yunzhi-tech.com'), findsOneWidget);
    expect(find.text(intro), findsOneWidget);
    expect(tester.widget<Text>(find.text(intro)).maxLines, isNull);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('编辑'), findsNothing);
  });

  testWidgets('320dp 双倍字号下预览页可滚动且不溢出', (tester) async {
    final info = {
      ...companyJson(),
      'name': '杭州云智科技有限公司',
      'address': '杭州市西湖区文三路 90 号东部软件园 6 幢 3 层',
      'intro': '专注企业级 SaaS 与智能招聘系统研发，产品覆盖简历解析、智能面试、人才库管理等模块。',
    };
    await pumpPage(
      tester,
      load: () async => info,
      size: const Size(320, 740),
      textScale: 2,
    );
    await tester.tap(find.byKey(const Key('company-info-preview')));
    await tester.pumpAndSettle();
    expect(find.text('企业信息预览'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('company-preview-card')), findsOneWidget);
    await tester.drag(
      find.byKey(const PageStorageKey('company-preview-scroll')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('企业简介'), findsOneWidget);
  });

  testWidgets('企业规模为六项单选并保存选中的规模', (tester) async {
    Map<String, Object?>? saved;
    var info = companyJson();
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        saved = body;
        info = {...info, ...body};
        return info;
      },
    );
    await tester.tap(find.byKey(const Key('company-info-size')));
    await tester.pumpAndSettle();
    expect(find.text('设置企业规模'), findsOneWidget);
    for (final option in const [
      '0-20人',
      '20-99人',
      '100-499人',
      '500-999人',
      '1000-9999人',
      '10000人以上',
    ]) {
      expect(find.text(option), findsOneWidget);
    }
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-size-option-3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('company-size-done')));
    await tester.pumpAndSettle();
    expect(saved?['size'], '500-999人');
    expect(find.text('企业信息已更新'), findsOneWidget);
    expect(find.text('500-999人'), findsOneWidget);
  });

  testWidgets('所在城市支持搜索、多选并通过完成保存', (tester) async {
    Map<String, Object?>? saved;
    var info = companyJson();
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        saved = body;
        info = {...info, ...body};
        return info;
      },
    );
    await tester.tap(find.byKey(const Key('company-info-city')));
    await tester.pumpAndSettle();
    expect(find.text('设置所在城市'), findsOneWidget);
    expect(find.byKey(const Key('company-city-selected-杭州')), findsOneWidget);
    expect(find.text('已选 1'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('company-city-search')),
      'shanghai',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('company-city-option-上海')), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-city-option-上海')));
    await tester.pumpAndSettle();
    expect(find.text('已选 2'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('company-city-search')),
      'beijing',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-city-option-北京')));
    await tester.pumpAndSettle();
    expect(find.text('已选 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('company-city-done')));
    await tester.pumpAndSettle();
    expect(saved?['city'], '杭州、上海、北京');
    expect(find.text('企业信息已更新'), findsOneWidget);
    expect(find.text('杭州、上海、北京'), findsOneWidget);
  });

  testWidgets('清除后可重新选择单个城市并保存', (tester) async {
    Map<String, Object?>? saved;
    var info = {...companyJson(), 'city': '杭州、上海、北京'};
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        saved = body;
        info = {...info, ...body};
        return info;
      },
    );
    await tester.tap(find.byKey(const Key('company-info-city')));
    await tester.pumpAndSettle();
    expect(find.text('已选 3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-city-clear')));
    await tester.pumpAndSettle();
    expect(find.text('已选 0'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('company-city-search')),
      'hangzhou',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-city-option-杭州')));
    await tester.pumpAndSettle();
    expect(find.text('已选 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-city-done')));
    await tester.pumpAndSettle();
    expect(saved?['city'], '杭州');
    expect(find.text('杭州'), findsOneWidget);
  });

  testWidgets('字母索引可快速定位到对应城市分组', (tester) async {
    var info = {...companyJson(), 'city': ''};
    await pumpPage(tester, load: () async => info);
    await tester.tap(find.byKey(const Key('company-info-city')));
    await tester.pumpAndSettle();
    expect(find.text('已选 0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-city-index-S')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('company-city-option-上海')), findsOneWidget);
    expect(find.byKey(const Key('company-city-option-北京')), findsNothing);
  });

  testWidgets('城市保存失败时保留多选结果并提示', (tester) async {
    await pumpPage(
      tester,
      save: (_) async => throw const ApiException('城市保存失败'),
    );
    await tester.tap(find.byKey(const Key('company-info-city')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('company-city-search')),
      'shanghai',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-city-option-上海')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-city-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('company-city-error')), findsOneWidget);
    expect(find.text('城市保存失败'), findsOneWidget);
    expect(find.text('已选 2'), findsOneWidget);
    expect(find.byKey(const Key('company-city-selected-上海')), findsOneWidget);
  });

  testWidgets('所属行业通过二级菜单单选并保存', (tester) async {
    Map<String, Object?>? saved;
    var info = {...companyJson(), 'industry': '互联网/软件服务'};
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        saved = body;
        info = {...info, ...body};
        return info;
      },
    );
    await tester.tap(find.byKey(const Key('company-info-industry')));
    await tester.pumpAndSettle();
    expect(find.text('设置所属行业'), findsOneWidget);
    expect(
      find.byKey(const Key('company-industry-option-软件服务')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('company-industry-group-设计')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-option-视觉设计')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-industry-done')));
    await tester.pumpAndSettle();

    expect(saved?['industry'], '视觉设计');
    expect(find.text('视觉设计'), findsOneWidget);
    expect(find.text('企业信息已更新'), findsOneWidget);
  });

  testWidgets('逐项编辑保存完整字段并刷新列表', (tester) async {
    Map<String, Object?>? saved;
    var info = companyJson();
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        saved = body;
        info = {...info, ...body};
        return info;
      },
    );
    await tester.tap(find.byKey(const Key('company-info-name')));
    await tester.pumpAndSettle();
    expect(find.text('设置企业名称'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('company-field-input')),
      ' 测试企业科技 ',
    );
    await tester.pump();
    expect(find.text('8/100'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-field-done')));
    await tester.pumpAndSettle();
    expect(saved?['name'], '测试企业科技');
    expect(saved?['industry'], '互联网');
    expect(saved?['size'], '100-499人');
    expect(saved?['city'], '杭州');
    expect(saved?['address'], '西湖区');
    expect(saved?['website'], 'https://example.com');
    expect(saved?['intro'], '专注招聘的企业');
    expect(saved?['logoUrl'], isNull);
    expect(find.text('企业信息已更新'), findsOneWidget);
    expect(find.text('测试企业科技'), findsOneWidget);
    expect(find.byKey(const Key('company-field-input')), findsNothing);
  });

  testWidgets('企业信息编辑页进入不自动聚焦，点击输入框才聚焦且点击外部收起', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byKey(const Key('company-info-name')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('company-field-input'));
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

  testWidgets('名称为空时阻止保存并提示', (tester) async {
    var saved = false;
    await pumpPage(
      tester,
      save: (_) async {
        saved = true;
        return companyJson();
      },
    );
    await tester.tap(find.byKey(const Key('company-info-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('company-field-input')), '   ');
    await tester.tap(find.byKey(const Key('company-field-done')));
    await tester.pumpAndSettle();
    expect(saved, isFalse);
    expect(find.text('企业名称不能为空'), findsOneWidget);
    expect(find.byKey(const Key('company-field-input')), findsOneWidget);
  });

  testWidgets('保存失败保留编辑页及输入，返回不写数据', (tester) async {
    var saved = false;
    await pumpPage(
      tester,
      save: (_) async {
        saved = true;
        throw const ApiException('企业名称已被使用');
      },
    );
    await tester.tap(find.byKey(const Key('company-info-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('company-field-input')), '新名称');
    await tester.tap(find.byKey(const Key('company-field-done')));
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    expect(find.text('企业名称已被使用'), findsOneWidget);
    expect(find.byKey(const Key('company-field-input')), findsOneWidget);
    expect(find.text('新名称'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-field-back')));
    await tester.pumpAndSettle();
    expect(find.text('企业信息'), findsOneWidget);
    expect(find.text('测试企业'), findsOneWidget);
  });

  testWidgets('公司头像选择上传后保存 logoUrl', (tester) async {
    var picked = false;
    var uploaded = false;
    String? savedLogo;
    var info = companyJson();
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        savedLogo = body['logoUrl']?.toString();
        info = {...info, ...body, 'logoUrl': ''};
        return info;
      },
      pickLogo: () async {
        picked = true;
        return CompanyLogo(name: 'logo.png', bytes: _onePixelPng);
      },
      uploadLogo: (logo) async {
        uploaded = true;
        expect(logo.name, 'logo.png');
        return '/profile/storage/uploads/7/2026/12/07/logo.png';
      },
    );
    await tester.tap(find.byKey(const Key('company-info-logo')));
    await tester.pumpAndSettle();
    expect(find.text('公司头像'), findsOneWidget);
    expect(find.byKey(const Key('avatar-preview-more')), findsOneWidget);
    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-action-camera')), findsOneWidget);
    expect(find.byKey(const Key('avatar-action-gallery')), findsOneWidget);
    expect(find.byKey(const Key('avatar-action-save')), findsNothing);
    await tester.tap(find.byKey(const Key('avatar-action-gallery')));
    await tester.pumpAndSettle();
    expect(picked, isTrue);
    expect(uploaded, isTrue);
    expect(savedLogo, '/profile/storage/uploads/7/2026/12/07/logo.png');
    expect(find.text('公司头像已更新'), findsOneWidget);
  });

  testWidgets('营业执照入口支持上传并保存 licenseUrl', (tester) async {
    var picked = false;
    var uploaded = false;
    String? savedLicense;
    var info = companyJson();
    await pumpPage(
      tester,
      load: () async => info,
      save: (body) async {
        savedLicense = body['licenseUrl']?.toString();
        info = {...info, ...body, 'licenseUrl': ''};
        return info;
      },
      pickLicense: () async {
        picked = true;
        return CompanyLogo(name: 'license.png', bytes: _onePixelPng);
      },
      uploadLicense: (image) async {
        uploaded = true;
        expect(image.name, 'license.png');
        return '/profile/storage/uploads/7/2026/12/08/license.png';
      },
    );
    expect(find.byKey(const Key('company-info-license')), findsOneWidget);
    expect(find.text('未上传'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-info-license')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('company-license-empty')), findsOneWidget);
    expect(find.text('尚未上传营业执照'), findsOneWidget);
    expect(find.textContaining('不会展示在求职者'), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-license-upload')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('company-license-camera')), findsOneWidget);
    expect(find.byKey(const Key('company-license-gallery')), findsOneWidget);
    await tester.tap(find.byKey(const Key('company-license-gallery')));
    await tester.pumpAndSettle();
    expect(picked, isTrue);
    expect(uploaded, isTrue);
    expect(savedLicense, '/profile/storage/uploads/7/2026/12/08/license.png');
    expect(find.byKey(const Key('company-license-change')), findsOneWidget);
    expect(find.text('营业执照已更新'), findsOneWidget);
  });

  testWidgets('已上传营业执照时显示已上传状态', (tester) async {
    await pumpPage(
      tester,
      load: () async => {
        ...companyJson(),
        'licenseUrl': '/profile/storage/uploads/7/2026/12/08/license.png',
      },
    );
    expect(find.text('已上传'), findsOneWidget);
  });

  testWidgets('简介编辑页字数计数显示在输入区右侧且不写入内容', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byKey(const Key('company-info-intro')));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('company-field-input'));
    final inputRect = tester.getRect(input);
    final counterRect = tester.getRect(
      find.byKey(const Key('company-field-counter')),
    );
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(inputRect.width, greaterThan(300));
    expect(counterRect.right, closeTo(inputRect.right, 1));
    expect(counterRect.top, greaterThanOrEqualTo(inputRect.top));
    expect(counterRect.bottom, lessThanOrEqualTo(inputRect.bottom));
    expect(find.text('7/4000'), findsOneWidget);
    expect(editable.controller.text, isNot(contains('7/4000')));

    await tester.enterText(input, '测试');
    await tester.pump();
    expect(find.text('2/4000'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      '测试',
    );
  });

  testWidgets('320dp 双倍字号下城市选择页可滚动且可定位', (tester) async {
    var info = {...companyJson(), 'city': ''};
    await pumpPage(
      tester,
      load: () async => info,
      size: const Size(320, 740),
      textScale: 2,
    );
    await tester.tap(find.byKey(const Key('company-info-city')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('company-city-index-S')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('company-city-option-上海')), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('company-city-list')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp 双倍字号下分组列表可滚动且不溢出', (tester) async {
    await pumpPage(tester, size: const Size(320, 740), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('company-info-license')), findsOneWidget);
  });
}
