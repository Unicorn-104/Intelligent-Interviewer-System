import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// 拍照得到的头像原始数据，交给现有头像/Logo 校验器继续校验。
class CapturedAvatarImage {
  const CapturedAvatarImage({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

const _allowedExtensions = {'jpg', 'jpeg', 'png', 'gif', 'bmp'};

/// 调起系统相机拍一张头像；取消返回 null。
Future<CapturedAvatarImage?> captureAvatarImage() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 90,
  );
  if (file == null) return null;
  return CapturedAvatarImage(
    name: _safeName(file.name, file.mimeType),
    bytes: await file.readAsBytes(),
  );
}

String _safeName(String original, String? mimeType) {
  final name = original.trim();
  final extension = name.contains('.')
      ? name.split('.').last.toLowerCase()
      : '';
  if (_allowedExtensions.contains(extension)) return name;
  final fallback = switch (mimeType?.toLowerCase()) {
    'image/png' => 'png',
    'image/gif' => 'gif',
    'image/bmp' => 'bmp',
    _ => 'jpg',
  };
  return 'avatar_${DateTime.now().millisecondsSinceEpoch}.$fallback';
}

/// 相机/相册权限或设备异常的可展示提示。
String? avatarCaptureError(Object error) {
  if (error is! PlatformException) return null;
  return switch (error.code) {
    'camera_access_denied' => '无法访问相机，请在系统设置中允许相机权限',
    'photo_access_denied' => '无法访问相册，请在系统设置中允许照片权限',
    'no_available_camera' => '当前设备没有可用相机',
    _ => '无法打开相机或相册，请稍后重试',
  };
}
