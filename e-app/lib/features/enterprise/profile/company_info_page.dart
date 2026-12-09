import 'package:flutter/material.dart';

import '../../../api/enterprise_settings_api.dart';
import '../../../config/app_config.dart';
import '../../../core/media/gallery_saver.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/resource_url.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import 'company_business_license_page.dart';
import 'company_city_picker_page.dart';
import 'company_industry_picker_page.dart';
import 'company_profile_preview_page.dart';
import 'data/business_license.dart';
import 'data/company_cities.dart';
import 'data/company_logo.dart';
import 'widgets/avatar_preview_page.dart';

String _saveErrorMessage(Object error) => switch (error) {
  ApiException() => error.message,
  FormatException() => error.message,
  _ => '企业信息保存失败，请稍后重试',
};

const _companySizeOptions = <String>[
  '0-20人',
  '20-99人',
  '100-499人',
  '500-999人',
  '1000-9999人',
  '10000人以上',
];

/// 企业信息管理：查看并维护求职者可见的企业对外展示资料。
///
/// 页面采用个人资料同款分组列表：头像、名称、行业等逐项进入编辑页，
/// 保存后立即写回；认证状态、展示范围等平台字段只读。
class CompanyInfoPage extends StatefulWidget {
  const CompanyInfoPage({
    super.key,
    this.load,
    this.save,
    this.pickLogo,
    this.captureLogo,
    this.uploadLogo,
    this.pickLicense,
    this.captureLicense,
    this.uploadLicense,
  });

  final Future<Map<String, dynamic>> Function()? load;
  final Future<Map<String, dynamic>> Function(Map<String, Object?> body)? save;
  final Future<CompanyLogo?> Function()? pickLogo;
  final Future<CompanyLogo?> Function()? captureLogo;
  final Future<String> Function(CompanyLogo logo)? uploadLogo;
  final Future<CompanyLogo?> Function()? pickLicense;
  final Future<CompanyLogo?> Function()? captureLicense;
  final Future<String> Function(CompanyLogo image)? uploadLicense;

  @override
  State<CompanyInfoPage> createState() => _CompanyInfoPageState();
}

class _CompanyInfoPageState extends State<CompanyInfoPage> {
  Map<String, dynamic>? _info;
  String? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await (widget.load ?? getCompanyInfo)();
      if (!mounted || request != _request) return;
      setState(() => _info = info);
    } catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = _loadError(error));
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  static String _loadError(Object error) => switch (error) {
    ApiException() => error.message,
    _ => '企业信息加载失败，请稍后重试',
  };

  String _text(Object? value, {String fallback = '未填写'}) {
    final raw = value?.toString().trim() ?? '';
    return raw.isEmpty ? fallback : raw;
  }

  String? _clean(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  bool get _verified =>
      _info?['verifyStatus'] == 1 || _info?['verified'] == true;

  Map<String, Object?> _body({String? field, Object? value}) {
    final info = _info ?? const <String, dynamic>{};
    final body = <String, Object?>{
      'name': _clean(info['name']),
      'industry': _clean(info['industry']),
      'size': _clean(info['size']),
      'city': _clean(info['city']),
      'address': _clean(info['address']),
      'website': _clean(info['website']),
      'intro': _clean(info['intro']),
      'logoUrl': _clean(info['logoUrl']),
      'licenseUrl': _clean(info['licenseUrl']),
    };
    if (field != null) body[field] = _clean(value);
    return body;
  }

  Future<String?> _persistField(String field, String? value) async {
    if (field == 'name' && (value == null || value.trim().isEmpty)) {
      return '企业名称不能为空';
    }
    try {
      final updated = await (widget.save ?? updateCompanyInfo)(
        _body(field: field, value: value),
      );
      if (!mounted) return null;
      setState(() => _info = updated);
      return null;
    } catch (error) {
      return _saveErrorMessage(error);
    }
  }

  Future<void> _openLogoPreview() async {
    final info = _info;
    if (info == null) return;
    final name = _text(info['name'], fallback: '未命名企业');
    final logo = resolveResourceUrl(
      _text(info['logoUrl'], fallback: ''),
      apiBaseUrl: AppConfig.apiBaseUrl,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AvatarPreviewPage(
          title: '公司头像',
          name: name,
          imageUrl: logo,
          onPickImage: _changeLogo,
          updatedMessage: '公司头像已更新',
        ),
      ),
    );
  }

  /// 选图、上传并立即保存到企业资料；返回预览页可直接展示的完整地址。
  Future<String?> _changeLogo(AvatarPickSource source) async {
    final logo = source == AvatarPickSource.camera
        ? await (widget.captureLogo ?? captureCompanyLogo)()
        : await (widget.pickLogo ?? pickCompanyLogo)();
    if (logo == null) return null;
    final path = await (widget.uploadLogo ?? (logo) => uploadCompanyLogo(logo))(
      logo,
    );
    final failure = await _persistField('logoUrl', path);
    if (failure != null) throw ApiException(failure);
    if (!mounted) return null;
    final resolved = resolveResourceUrl(path, apiBaseUrl: AppConfig.apiBaseUrl);
    if (resolved == null) {
      throw const AvatarActionException('图片地址无效，请稍后重试');
    }
    return resolved;
  }

  Future<void> _openBusinessLicense() async {
    final info = _info;
    if (info == null) return;
    final license = resolveResourceUrl(
      _text(info['licenseUrl'], fallback: ''),
      apiBaseUrl: AppConfig.apiBaseUrl,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CompanyBusinessLicensePage(
          companyName: _text(info['name'], fallback: '未命名企业'),
          imageUrl: license,
          onPickImage: _changeBusinessLicense,
        ),
      ),
    );
  }

  Future<String?> _changeBusinessLicense(AvatarPickSource source) async {
    final image = source == AvatarPickSource.camera
        ? await (widget.captureLicense ?? captureBusinessLicense)()
        : await (widget.pickLicense ?? pickBusinessLicense)();
    if (image == null) return null;
    final path =
        await (widget.uploadLicense ?? (image) => uploadBusinessLicense(image))(
          image,
        );
    final failure = await _persistField('licenseUrl', path);
    if (failure != null) throw ApiException(failure);
    if (!mounted) return null;
    final resolved = resolveResourceUrl(path, apiBaseUrl: AppConfig.apiBaseUrl);
    if (resolved == null) {
      throw const AvatarActionException('图片地址无效，请稍后重试');
    }
    return resolved;
  }

  Future<void> _editField({
    required String field,
    required String title,
    required int maxLength,
    bool multiline = false,
    String? hint,
    TextInputType? keyboard,
  }) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _CompanyFieldEditPage(
          title: title,
          initial: _text(_info?[field], fallback: ''),
          maxLength: maxLength,
          multiline: multiline,
          hint: hint,
          keyboard: keyboard,
          validate: field == 'name'
              ? (value) => value.isEmpty ? '企业名称不能为空' : null
              : null,
          onSubmit: (value) => _persistField(field, value),
        ),
      ),
    );
    if (saved == true && mounted) _message('企业信息已更新');
  }

  Future<void> _editSize() async {
    final saved = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _CompanySizeEditPage(
          initial: _text(_info?['size'], fallback: ''),
          onSubmit: (value) => _persistField('size', value),
        ),
      ),
    );
    if (saved != null && mounted) _message('企业信息已更新');
  }

  Future<void> _editIndustry() async {
    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CompanyIndustryPickerPage(
          initialIndustry: _text(_info?['industry'], fallback: ''),
          onSubmit: (industry) => _persistField('industry', industry),
        ),
      ),
    );
    if (selected != null && mounted) _message('企业信息已更新');
  }

  Future<void> _editCity() async {
    final selected = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => CompanyCityPickerPage(
          initialSelected: parseCompanyCities(
            _text(_info?['city'], fallback: ''),
          ),
          onSubmit: (cities) => _persistField('city', cities.join('、')),
        ),
      ),
    );
    if (selected != null && mounted) _message('企业信息已更新');
  }

  void _openPreview() {
    final info = _info;
    if (info == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => CompanyProfilePreviewPage(info: info)),
    );
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 1500),
        content: Text(text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: ModulePageAppBar(
      title: '企业信息',
      backKey: const Key('company-info-back'),
      actions: [
        if (!_loading && _error == null && _info != null)
          TextButton(
            key: const Key('company-info-preview'),
            onPressed: _openPreview,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.interactive,
              minimumSize: const Size(52, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              '预览',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
        const SizedBox(width: 4),
      ],
    ),
    body: _bodyView(),
  );

  Widget _bodyView() {
    if (_loading) return const SkeletonList(rows: 4);
    if (_error != null || _info == null) {
      return PageMessage(
        icon: Icons.business_outlined,
        title: '企业信息加载失败',
        message: _error ?? '暂无企业信息',
        onAction: reload,
      );
    }
    final info = _info!;
    final name = _text(info['name'], fallback: '未命名企业');
    final logo =
        resolveResourceUrl(
          _text(info['logoUrl'], fallback: ''),
          apiBaseUrl: AppConfig.apiBaseUrl,
        ) ??
        '';
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        key: const PageStorageKey('company-info-scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          _group([
            _row(
              key: const Key('company-info-logo'),
              label: '公司头像',
              onTap: _openLogoPreview,
              trailing: SizedBox(
                width: 40,
                height: 40,
                child: _logoAvatar(name, logo),
              ),
              valueGap: 4,
            ),
            _row(
              key: const Key('company-info-name'),
              label: '企业名称',
              value: _text(info['name']),
              onTap: () => _editField(
                field: 'name',
                title: '设置企业名称',
                maxLength: 100,
                hint: '必填，最长 100 字',
              ),
            ),
            _row(
              key: const Key('company-info-industry'),
              label: '所属行业',
              value: _text(info['industry']),
              last: true,
              onTap: _editIndustry,
            ),
          ]),
          _group([
            _row(
              key: const Key('company-info-size'),
              label: '企业规模',
              value: _text(info['size']),
              onTap: _editSize,
            ),
            _row(
              key: const Key('company-info-city'),
              label: '所在城市',
              value: _text(info['city']),
              onTap: _editCity,
            ),
            _row(
              key: const Key('company-info-address'),
              label: '详细地址',
              value: _text(info['address']),
              last: true,
              onTap: () => _editField(
                field: 'address',
                title: '设置详细地址',
                maxLength: 200,
                hint: '请输入详细地址',
              ),
            ),
          ]),
          _group([
            _row(
              key: const Key('company-info-website'),
              label: '官网',
              value: _text(info['website']),
              onTap: () => _editField(
                field: 'website',
                title: '设置官网',
                maxLength: 255,
                hint: 'https://',
                keyboard: TextInputType.url,
              ),
            ),
            _row(
              key: const Key('company-info-intro'),
              label: '企业简介',
              value: _text(info['intro']),
              last: true,
              onTap: () => _editField(
                field: 'intro',
                title: '编辑企业简介',
                maxLength: 4000,
                multiline: true,
                hint: '介绍企业业务、团队与招聘亮点',
              ),
            ),
          ]),
          _group([
            _row(
              key: const Key('company-info-license'),
              label: '营业执照',
              value: _text(info['licenseUrl'], fallback: '').isEmpty
                  ? '未上传'
                  : '已上传',
              valueColor: _text(info['licenseUrl'], fallback: '').isEmpty
                  ? AppColors.textMuted
                  : AppColors.success,
              last: true,
              onTap: _openBusinessLicense,
            ),
          ]),
          _group([
            _row(
              label: '认证状态',
              value: _verified ? '已认证' : '未认证',
              valueColor: _verified ? AppColors.success : AppColors.textMuted,
              chevron: false,
            ),
            _row(
              label: '展示范围',
              value: '求职者可见',
              valueColor: AppColors.interactive,
              chevron: false,
              last: true,
            ),
          ]),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              '以上信息将展示在求职者的企业主页与岗位详情中；认证状态由平台审核维护。\n'
              '营业执照仅用于企业认证审核，不会展示给求职者。',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _logoAvatar(String name, String logo) {
    final fallback = Container(
      decoration: const BoxDecoration(
        color: AppColors.interactive,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '企' : name.substring(0, 1),
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
    );
    if (logo.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        logo,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  Widget _group(List<Widget> rows) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    color: AppColors.canvas,
    child: Column(children: rows),
  );

  Widget _row({
    Key? key,
    required String label,
    String? value,
    Widget? trailing,
    bool chevron = true,
    Color? valueColor,
    bool last = false,
    double valueGap = 8,
    int valueMaxLines = 1,
    VoidCallback? onTap,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.only(
        left: 16,
        right: onTap == null && !chevron ? 16 : 8,
      ),
      decoration: last
          ? null
          : const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.hairline, width: .5),
              ),
            ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.ink, fontSize: 16),
            ),
          ),
          ?trailing,
          if (value != null)
            Expanded(
              flex: 5,
              child: Padding(
                padding: EdgeInsets.only(left: valueGap),
                child: Text(
                  value,
                  maxLines: valueMaxLines,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: valueColor ?? AppColors.body,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          if (chevron)
            const Padding(
              padding: EdgeInsets.only(left: 6, right: 4),
              child: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Color(0xffc7c7cc),
              ),
            ),
        ],
      ),
    ),
  );
}

/// 单项文本编辑页：沿用个人资料的「设置名字」样式，右上角完成即保存。
class _CompanyFieldEditPage extends StatefulWidget {
  const _CompanyFieldEditPage({
    required this.title,
    required this.initial,
    required this.maxLength,
    required this.onSubmit,
    this.multiline = false,
    this.hint,
    this.keyboard,
    this.validate,
  });

  final String title;
  final String initial;
  final int maxLength;
  final bool multiline;
  final String? hint;
  final TextInputType? keyboard;
  final String? Function(String value)? validate;
  final Future<String?> Function(String value) onSubmit;

  @override
  State<_CompanyFieldEditPage> createState() => _CompanyFieldEditPageState();
}

class _CompanyFieldEditPageState extends State<_CompanyFieldEditPage> {
  late final TextEditingController _input = TextEditingController(
    text: widget.initial,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    if (_saving) return;
    final value = _input.text.trim();
    final invalid = widget.validate?.call(value);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final failure = await widget.onSubmit(value);
      if (!mounted) return;
      if (failure != null) {
        setState(() {
          _error = failure;
          _saving = false;
        });
        return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _saveErrorMessage(error);
          _saving = false;
        });
      }
    }
  }

  Widget _inputField() => TextField(
    key: const Key('company-field-input'),
    controller: _input,
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    enabled: !_saving,
    maxLength: widget.maxLength,
    minLines: 1,
    maxLines: widget.multiline ? null : 1,
    keyboardType: widget.multiline ? TextInputType.multiline : widget.keyboard,
    style: const TextStyle(color: AppColors.ink, fontSize: 16),
    decoration: InputDecoration(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      hintText: widget.hint,
      counterText: '',
      isDense: true,
    ),
  );

  Widget _counterText(TextEditingValue value, {Key? key}) => Text(
    '${value.text.characters.length}/${widget.maxLength}',
    key: key,
    maxLines: 1,
    softWrap: false,
    style: const TextStyle(color: AppColors.muted, fontSize: 11),
  );

  Widget _counter() => ValueListenableBuilder<TextEditingValue>(
    valueListenable: _input,
    builder: (_, value, _) =>
        _counterText(value, key: const Key('company-field-counter')),
  );

  Widget _multilineInput() => LayoutBuilder(
    builder: (context, constraints) {
      final contentWidth = constraints.maxWidth > 14
          ? constraints.maxWidth - 14
          : constraints.maxWidth;
      return ValueListenableBuilder<TextEditingValue>(
        valueListenable: _input,
        builder: (context, value, _) {
          final textPainter = TextPainter(
            text: TextSpan(
              text: value.text,
              style: const TextStyle(color: AppColors.ink, fontSize: 16),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: contentWidth);
          final lines = textPainter.computeLineMetrics();
          final lastLineWidth = lines.isEmpty ? 0.0 : lines.last.width;
          final lastLineHeight = lines.isEmpty ? 0.0 : lines.last.height;
          final counterPainter = TextPainter(
            text: TextSpan(
              text: '${value.text.characters.length}/${widget.maxLength}',
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final hasRoom =
              contentWidth - lastLineWidth >= counterPainter.width + 16;
          final counterBottom = hasRoom
              ? ((lastLineHeight - counterPainter.height) / 2)
                    .clamp(0.0, double.infinity)
                    .toDouble()
              : 0.0;
          return Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(
                  bottom: hasRoom ? 0 : counterPainter.height + 4,
                ),
                child: _inputField(),
              ),
              Positioned(
                right: 0,
                bottom: counterBottom,
                child: IgnorePointer(
                  child: _counterText(
                    value,
                    key: const Key('company-field-counter'),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: AppColors.canvas,
        leading: IconButton(
          key: const Key('company-field-back'),
          tooltip: '返回',
          onPressed: _saving ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(color: AppColors.ink, fontSize: 18),
        ),
        actions: [
          TextButton(
            key: const Key('company-field-done'),
            onPressed: _saving ? null : _done,
            child: Text(
              _saving ? '保存中…' : '完成',
              style: const TextStyle(
                color: AppColors.interactive,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 8),
        children: [
          Container(
            color: AppColors.canvas,
            padding: EdgeInsets.fromLTRB(
              16,
              widget.multiline ? 12 : 6,
              16,
              widget.multiline ? 12 : 6,
            ),
            child: widget.multiline
                ? _multilineInput()
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: _inputField()),
                      const SizedBox(width: 8),
                      _counter(),
                    ],
                  ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                _error!,
                key: const Key('company-field-error'),
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ),
        ],
      ),
    ),
  );
}

/// 企业规模单选页：六个固定区间，选中后点完成保存。
class _CompanySizeEditPage extends StatefulWidget {
  const _CompanySizeEditPage({required this.initial, required this.onSubmit});

  final String initial;
  final Future<String?> Function(String value) onSubmit;

  @override
  State<_CompanySizeEditPage> createState() => _CompanySizeEditPageState();
}

class _CompanySizeEditPageState extends State<_CompanySizeEditPage> {
  late String? _selected = _companySizeOptions.contains(widget.initial)
      ? widget.initial
      : null;
  bool _saving = false;
  String? _error;

  Future<void> _done() async {
    if (_saving || _selected == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final failure = await widget.onSubmit(_selected!);
      if (!mounted) return;
      if (failure != null) {
        setState(() {
          _error = failure;
          _saving = false;
        });
        return;
      }
      Navigator.pop(context, _selected);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _saveErrorMessage(error);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: AppColors.canvas,
        leading: IconButton(
          key: const Key('company-size-back'),
          tooltip: '返回',
          onPressed: _saving ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        title: const Text(
          '设置企业规模',
          style: TextStyle(color: AppColors.ink, fontSize: 18),
        ),
        actions: [
          TextButton(
            key: const Key('company-size-done'),
            onPressed: _saving || _selected == null ? null : _done,
            child: Text(
              _saving ? '保存中…' : '完成',
              style: TextStyle(
                color: _selected == null
                    ? AppColors.textMuted
                    : AppColors.interactive,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 8),
        children: [
          Container(
            color: AppColors.canvas,
            child: Column(
              children: [
                for (final (index, label) in _companySizeOptions.indexed)
                  InkWell(
                    key: ValueKey('company-size-option-$index'),
                    onTap: _saving
                        ? null
                        : () => setState(() => _selected = label),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: index == _companySizeOptions.length - 1
                          ? null
                          : const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: AppColors.hairline,
                                  width: .5,
                                ),
                              ),
                            ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          if (_selected == label)
                            const Icon(
                              Icons.check_rounded,
                              size: 22,
                              color: AppColors.interactive,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                _error!,
                key: const Key('company-size-error'),
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ),
        ],
      ),
    ),
  );
}
