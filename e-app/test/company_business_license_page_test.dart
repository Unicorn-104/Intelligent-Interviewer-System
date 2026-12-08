import 'dart:convert';
import 'dart:typed_data';

import 'package:enterprise_recruiter/features/enterprise/profile/company_business_license_page.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/widgets/avatar_preview_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _onePixelPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgwJ/lZc9WQAAAABJRU5ErkJggg==',
  ),
);

void main() {
  testWidgets('营业执照可查看大图并保存到手机', (tester) async {
    String? savedUrl;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CompanyBusinessLicensePage(
          companyName: '测试企业',
          imageUrl: 'https://example.com/license.png',
          imageProviderBuilder: (_) => MemoryImage(_onePixelPng),
          saveImage: (url) async => savedUrl = url,
          onPickImage: (_) async => 'https://example.com/license-new.png',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();
    expect(find.byKey(const Key('company-license-empty')), findsNothing);
    expect(
      find.byKey(
        const ValueKey<String>('company-license-image-card'),
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey<String>('company-license-image'),
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('company-license-change')), findsOneWidget);
    expect(find.textContaining('不会展示在求职者'), findsOneWidget);

    final save = tester.widget<OutlinedButton>(
      find.byKey(
        const ValueKey<String>('company-license-save'),
        skipOffstage: false,
      ),
    );
    save.onPressed!();
    await tester.pumpAndSettle();
    expect(savedUrl, contains('license.png'));
    expect(find.text('已保存到手机相册'), findsOneWidget);
  });

  testWidgets('营业执照支持从相册更换图片', (tester) async {
    var picked = false;
    String? current = 'https://example.com/license.png';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CompanyBusinessLicensePage(
          companyName: '测试企业',
          imageUrl: current,
          imageProviderBuilder: (_) => MemoryImage(_onePixelPng),
          onPickImage: (source) async {
            picked = source == AvatarPickSource.gallery;
            current = 'https://example.com/license-new.png';
            return current;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-license-change')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('company-license-gallery')));
    await tester.pumpAndSettle();
    expect(picked, isTrue);
    expect(find.text('营业执照已更新'), findsOneWidget);
  });
}
