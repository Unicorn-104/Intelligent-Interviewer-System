import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/media/gallery_saver.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../theme/app_theme.dart';
import '../data/avatar_camera.dart';

/// 头像图片来源：拍照或系统相册。
enum AvatarPickSource { camera, gallery }

/// 微信式头像预览：黑底大图、右上更多、底部操作面板。
///
/// 预览页只负责展示和触发回调，真正的选图、上传与资料保存仍由来源页面处理。
class AvatarPreviewPage extends StatefulWidget {
  const AvatarPreviewPage({
    super.key,
    required this.title,
    required this.name,
    required this.imageUrl,
    required this.onPickImage,
    this.updatedMessage = '头像已更新',
    this.saveImage,
    this.imageProviderBuilder,
  });

  final String title;
  final String name;
  final String? imageUrl;
  final Future<String?> Function(AvatarPickSource source) onPickImage;
  final String updatedMessage;
  final Future<void> Function(String imageUrl)? saveImage;
  final ImageProvider Function(String url)? imageProviderBuilder;

  @override
  State<AvatarPreviewPage> createState() => _AvatarPreviewPageState();
}

class _AvatarPreviewPageState extends State<AvatarPreviewPage> {
  String? _imageUrl;
  var _revision = 0;
  var _busy = false, _saving = false, _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _imageUrl = widget.imageUrl;
  }

  String get _fallbackName {
    final name = widget.name.trim();
    return name.isEmpty ? '企' : name.characters.first;
  }

  String _withRevision(String url) {
    return '$url${url.contains('?') ? '&' : '?'}v=$_revision';
  }

  void _markLoadFailed() {
    if (_loadFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_loadFailed) setState(() => _loadFailed = true);
    });
  }

  Future<void> _pick(AvatarPickSource source) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final url = await widget.onPickImage(source);
      if (!mounted || url == null || url.trim().isEmpty) return;
      setState(() {
        _imageUrl = url;
        _revision++;
        _loadFailed = false;
      });
      _message(widget.updatedMessage);
    } catch (error) {
      if (mounted) _message(avatarActionError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final url = _imageUrl;
    if (_saving || url == null || url.isEmpty) return;
    setState(() => _saving = true);
    try {
      await (widget.saveImage ?? saveNetworkImageToGallery)(url);
      if (mounted) _message('已保存到手机相册');
    } catch (error) {
      if (mounted) _message(avatarActionError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(compactSnackBar(text));
  }

  Future<void> _showActions() async {
    final canSave =
        _imageUrl != null && _imageUrl!.trim().isNotEmpty && !_loadFailed;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (sheetContext) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _actionTile(
                    key: const Key('avatar-action-camera'),
                    label: '拍照',
                    sheetContext: sheetContext,
                    onPressed: () => _pick(AvatarPickSource.camera),
                  ),
                  const _ActionDivider(),
                  _actionTile(
                    key: const Key('avatar-action-gallery'),
                    label: '从手机相册选择',
                    sheetContext: sheetContext,
                    onPressed: () => _pick(AvatarPickSource.gallery),
                  ),
                  if (canSave) ...[
                    const _ActionDivider(),
                    _actionTile(
                      key: const Key('avatar-action-save'),
                      label: '保存到手机',
                      sheetContext: sheetContext,
                      onPressed: _save,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: _actionTile(
                key: const Key('avatar-action-cancel'),
                label: '取消',
                sheetContext: sheetContext,
                onPressed: () async {},
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionTile({
    required Key key,
    required String label,
    required BuildContext sheetContext,
    required Future<void> Function() onPressed,
  }) {
    return InkWell(
      key: key,
      onTap: () {
        Navigator.of(sheetContext).pop();
        unawaited(onPressed());
      },
      child: SizedBox(
        height: 56,
        width: double.infinity,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xff191919),
              fontSize: 17,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _fallbackAvatar() {
    return Center(
      child: Container(
        key: const Key('avatar-preview-fallback'),
        width: 172,
        height: 172,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.interactive,
          shape: BoxShape.circle,
        ),
        child: Text(
          _fallbackName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 62,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _imageView() {
    final url = _imageUrl?.trim() ?? '';
    if (url.isEmpty || _loadFailed) return _fallbackAvatar();
    final resolvedUrl = _withRevision(url);
    final provider =
        widget.imageProviderBuilder?.call(resolvedUrl) ??
        NetworkImage(
          resolvedUrl,
          headers: const {'Referer': 'http://localhost/'},
        );
    return InteractiveViewer(
      minScale: 1,
      maxScale: 4,
      child: SizedBox.expand(
        child: Image(
          image: provider,
          key: const Key('avatar-preview-image'),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) {
            _markLoadFailed();
            return _fallbackAvatar();
          },
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const Center(
              child: SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white70,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          leadingWidth: 56,
          leading: IconButton(
            key: const Key('avatar-preview-back'),
            tooltip: '返回',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          title: Text(
            widget.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w500,
            ),
          ),
          actions: [
            IconButton(
              key: const Key('avatar-preview-more'),
              tooltip: '更多',
              onPressed: _showActions,
              icon: const Icon(
                Icons.more_horiz_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(width: 4),
          ],
          systemOverlayStyle: SystemUiOverlayStyle.light,
        ),
        body: Stack(
          children: [
            Positioned.fill(child: _imageView()),
            if (_busy || _saving)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 28,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0x99000000),
                      borderRadius: BorderRadius.all(Radius.circular(18)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Text(
                        '处理中…',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionDivider extends StatelessWidget {
  const _ActionDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: .5, thickness: .5, color: Color(0xffe5e5e5));
  }
}

/// 将选图/保存异常转成一句用户能理解的提示。
String avatarActionError(Object error) {
  final captureMessage = avatarCaptureError(error);
  if (captureMessage != null) return captureMessage;
  return switch (error) {
    AvatarActionException() => error.message,
    ApiException() => error.message,
    FormatException() => error.message.toString(),
    _ => '操作失败，请稍后重试',
  };
}
