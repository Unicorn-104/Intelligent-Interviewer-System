import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 头像操作的可直接展示异常。
class AvatarActionException implements Exception {
  const AvatarActionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 下载公开头像并写入 Android 系统相册。
///
/// 后端图片地址可能使用项目私有 CA，因此复用 Flutter 的全局
/// [HttpOverrides] 与 `Image.network` 相同的 Referer 请求头。
Future<void> saveNetworkImageToGallery(String imageUrl) async {
  final bytes = await _download(imageUrl);
  if (bytes.isEmpty) {
    throw const AvatarActionException('图片为空，无法保存');
  }
  if (!Platform.isAndroid) {
    throw const AvatarActionException('当前设备暂不支持保存到相册');
  }
  final extension = _extensionOf(bytes);
  try {
    final saved =
        await const MethodChannel(
          'com.intelligentinterviewer.enterprise_recruiter/media',
        ).invokeMethod<String>('saveImageToGallery', {
          'bytes': bytes,
          'fileName':
              'avatar_${DateTime.now().millisecondsSinceEpoch}.$extension',
          'mimeType': _mimeOf(extension),
        });
    if (saved == null || saved.trim().isEmpty) {
      throw const AvatarActionException('保存失败，请稍后重试');
    }
  } on PlatformException catch (error) {
    throw AvatarActionException(
      error.code == 'unsupported' ? '当前系统版本不支持保存到相册' : '保存失败，请检查相册权限后重试',
    );
  }
}

Future<Uint8List> _download(String imageUrl) async {
  final uri = Uri.tryParse(imageUrl);
  if (uri == null || !['http', 'https'].contains(uri.scheme)) {
    throw const AvatarActionException('图片地址无效，无法保存');
  }
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.refererHeader, 'http://localhost/');
    final response = await request.close();
    if (response.statusCode == HttpStatus.notFound) {
      throw const AvatarActionException('图片不存在或已被删除');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AvatarActionException('图片下载失败，请稍后重试');
    }
    return await consolidateHttpClientResponseBytes(response);
  } on AvatarActionException {
    rethrow;
  } catch (_) {
    throw const AvatarActionException('图片下载失败，请稍后重试');
  } finally {
    client.close(force: true);
  }
}

String _extensionOf(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    return 'png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'jpg';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return 'gif';
  }
  if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4d) {
    return 'bmp';
  }
  return 'jpg';
}

String _mimeOf(String extension) => switch (extension) {
  'png' => 'image/png',
  'gif' => 'image/gif',
  'bmp' => 'image/bmp',
  _ => 'image/jpeg',
};
