import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/media/gallery_saver.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/module_page_app_bar.dart';
import 'widgets/avatar_preview_page.dart';

/// 营业执照管理：上传、查看大图或更换图片。
///
/// 营业执照属于企业认证材料，只在招聘端维护，不展示给求职者。
class CompanyBusinessLicensePage extends StatefulWidget {
  const CompanyBusinessLicensePage({
    super.key,
    required this.companyName,
    required this.imageUrl,
    required this.onPickImage,
    this.imageProviderBuilder,
    this.saveImage,
  });

  final String companyName;
  final String? imageUrl;
  final Future<String?> Function(AvatarPickSource source) onPickImage;
  final ImageProvider Function(String url)? imageProviderBuilder;
  final Future<void> Function(String url)? saveImage;

  @override
  State<CompanyBusinessLicensePage> createState() =>
      _CompanyBusinessLicensePageState();
}

class _CompanyBusinessLicensePageState
    extends State<CompanyBusinessLicensePage> {
  String? _imageUrl;
  var _revision = 0;
  var _busy = false;
  var _saving = false;
  var _loadFailed = false;

  @override
  void initState() {
    super.initState();
    final image = widget.imageUrl?.trim() ?? '';
    _imageUrl = image.isEmpty ? null : image;
  }

  String _withRevision(String url) =>
      '$url${url.contains('?') ? '&' : '?'}v=$_revision';

  ImageProvider _provider(String url) =>
      widget.imageProviderBuilder?.call(url) ??
      NetworkImage(url, headers: const {'Referer': 'http://localhost/'});

  void _markLoadFailed() {
    if (_loadFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_loadFailed) setState(() => _loadFailed = true);
    });
  }

  Future<void> _choose() async {
    if (_busy) return;
    final source = await showModalBottomSheet<AvatarPickSource>(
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
                  _sheetAction(
                    key: const Key('company-license-camera'),
                    label: '拍照',
                    onTap: () =>
                        Navigator.pop(sheetContext, AvatarPickSource.camera),
                  ),
                  const Divider(height: .5, thickness: .5),
                  _sheetAction(
                    key: const Key('company-license-gallery'),
                    label: '从手机相册选择',
                    onTap: () =>
                        Navigator.pop(sheetContext, AvatarPickSource.gallery),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: _sheetAction(
                key: const Key('company-license-cancel'),
                label: '取消',
                onTap: () => Navigator.pop(sheetContext),
              ),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pick(source);
  }

  Future<void> _pick(AvatarPickSource source) async {
    setState(() => _busy = true);
    try {
      final url = await widget.onPickImage(source);
      if (!mounted || url == null || url.trim().isEmpty) return;
      setState(() {
        _imageUrl = url.trim();
        _revision++;
        _loadFailed = false;
      });
      _message('营业执照已更新');
    } catch (error) {
      if (mounted) _message(avatarActionError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1600),
          content: Text(text),
        ),
      );
  }

  Future<void> _saveToGallery() async {
    final url = _imageUrl;
    if (_saving || url == null || url.isEmpty || _loadFailed) return;
    setState(() => _saving = true);
    try {
      await (widget.saveImage ?? saveNetworkImageToGallery)(_withRevision(url));
      if (mounted) _message('已保存到手机相册');
    } catch (error) {
      if (mounted) _message(avatarActionError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _sheetAction({
    required Key key,
    required String label,
    required VoidCallback onTap,
  }) => InkWell(
    key: key,
    onTap: onTap,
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

  Widget _imageCard() => Container(
    key: const Key('company-license-image-card'),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(12),
    ),
    child: InkWell(
      key: const Key('company-license-preview'),
      onTap: _loadFailed ? null : _openViewer,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 430),
        child: _loadFailed
            ? _failedView()
            : Image(
                key: const Key('company-license-image'),
                image: _provider(_withRevision(_imageUrl!)),
                width: double.infinity,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) {
                  _markLoadFailed();
                  return _failedView();
                },
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 220,
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
              ),
      ),
    ),
  );

  Widget _failedView() => const SizedBox(
    height: 220,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, size: 40, color: AppColors.muted),
          SizedBox(height: 10),
          Text(
            '图片加载失败，可重新上传',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
      ),
    ),
  );

  Widget _emptyView() => Container(
    key: const Key('company-license-empty'),
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.interactive.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(
            Icons.badge_outlined,
            color: AppColors.interactive,
            size: 32,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '尚未上传营业执照',
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '请上传营业执照原件照片，确保企业名称、统一社会信用代码清晰完整。',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton.icon(
            key: const Key('company-license-upload'),
            onPressed: _busy ? null : _choose,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
            label: Text(_busy ? '上传中…' : '上传营业执照'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.interactive,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _openViewer() async {
    final url = _imageUrl;
    if (url == null || url.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _LicenseViewerPage(
          imageUrl: _withRevision(url),
          imageProviderBuilder: widget.imageProviderBuilder,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: ModulePageAppBar(
      title: '营业执照',
      backKey: const Key('company-license-back'),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (_imageUrl == null) _emptyView() else _imageCard(),
        if (_imageUrl != null) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: FilledButton(
              key: const Key('company-license-change'),
              onPressed: _busy ? null : _choose,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.interactive,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(_busy ? '上传中…' : '更换营业执照'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: OutlinedButton.icon(
              key: const Key('company-license-save'),
              onPressed: _saving || _loadFailed ? null : _saveToGallery,
              icon: _saving
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 20),
              label: Text(_saving ? '保存中…' : '保存到手机'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.interactive,
                side: const BorderSide(color: AppColors.interactive),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '点击图片可查看大图',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 18),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            '营业执照仅用于企业认证审核，不会展示在求职者的企业主页或岗位详情中。请确保图片真实、清晰，不得涂改。',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6),
          ),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
      ],
    ),
  );
}

class _LicenseViewerPage extends StatelessWidget {
  const _LicenseViewerPage({required this.imageUrl, this.imageProviderBuilder});

  final String imageUrl;
  final ImageProvider Function(String url)? imageProviderBuilder;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: const Text('营业执照', style: TextStyle(fontSize: 17)),
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    body: InteractiveViewer(
      minScale: 1,
      maxScale: 4,
      child: Center(
        child: Image(
          image:
              imageProviderBuilder?.call(imageUrl) ??
              NetworkImage(
                imageUrl,
                headers: const {'Referer': 'http://localhost/'},
              ),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              const Text('图片加载失败', style: TextStyle(color: Colors.white70)),
        ),
      ),
    ),
  );
}
