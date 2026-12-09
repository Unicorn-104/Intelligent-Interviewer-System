import 'dart:convert';
import 'dart:typed_data';

import 'package:enterprise_recruiter/features/enterprise/profile/widgets/avatar_preview_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgwJ/lZc9WQAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets('头像预览页三点面板支持拍照、相册和保存', (tester) async {
    AvatarPickSource? picked;
    String? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AvatarPreviewPage(
          title: '头像',
          name: '乔瑟夫',
          imageUrl: 'https://example.com/avatar.png',
          imageProviderBuilder: (_) => MemoryImage(_onePixelPng),
          onPickImage: (source) async {
            picked = source;
            return 'https://example.com/avatar-new.png';
          },
          saveImage: (url) async => saved = url,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('头像'), findsOneWidget);
    expect(find.byKey(const Key('avatar-preview-more')), findsOneWidget);

    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    expect(find.text('拍照'), findsOneWidget);
    expect(find.text('从手机相册选择'), findsOneWidget);
    expect(find.text('保存到手机'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);

    await tester.tap(find.byKey(const Key('avatar-action-camera')));
    await tester.pumpAndSettle();
    expect(picked, AvatarPickSource.camera);
    expect(find.text('头像已更新'), findsOneWidget);

    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-action-gallery')));
    await tester.pumpAndSettle();
    expect(picked, AvatarPickSource.gallery);

    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-action-save')));
    await tester.pumpAndSettle();
    expect(saved, 'https://example.com/avatar-new.png');
    expect(find.text('已保存到手机相册'), findsOneWidget);
  });

  testWidgets('没有头像时显示首字兜底且不提供保存', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AvatarPreviewPage(
          title: '公司头像',
          name: '杭州云智科技有限公司',
          imageUrl: null,
          onPickImage: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-preview-fallback')), findsOneWidget);
    expect(find.text('杭'), findsOneWidget);
    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-action-save')), findsNothing);
    expect(find.byKey(const Key('avatar-action-gallery')), findsOneWidget);
  });

  testWidgets('图片加载失败时显示首字兜底且不提供保存', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AvatarPreviewPage(
          title: '公司头像',
          name: '杭州云智科技有限公司',
          imageUrl: 'https://example.com/broken.png',
          imageProviderBuilder: (_) => MemoryImage(Uint8List(0)),
          onPickImage: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-preview-fallback')), findsOneWidget);
    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-action-save')), findsNothing);
    expect(find.byKey(const Key('avatar-action-camera')), findsOneWidget);
  });

  testWidgets('320dp 双倍字号下预览与操作面板不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: AvatarPreviewPage(
          title: '公司头像',
          name: '杭州云智科技有限公司',
          imageUrl: 'https://example.com/avatar.png',
          imageProviderBuilder: (_) => MemoryImage(_onePixelPng),
          onPickImage: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('avatar-preview-more')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('avatar-action-cancel')), findsOneWidget);
  });
}
