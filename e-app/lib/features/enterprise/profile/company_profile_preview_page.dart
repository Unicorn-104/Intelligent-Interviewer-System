import 'package:flutter/material.dart';

import '../../../config/app_config.dart';
import '../../../core/network/resource_url.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';

/// 企业主页预览：按求职者视角展示当前企业对外资料。
///
/// 数据直接使用企业信息页已保存的字段，只读展示，不提供编辑或上传入口。
class CompanyProfilePreviewPage extends StatelessWidget {
  const CompanyProfilePreviewPage({super.key, required this.info});

  final Map<String, dynamic> info;

  String _text(Object? value, {String fallback = '未填写'}) {
    final raw = value?.toString().trim() ?? '';
    return raw.isEmpty ? fallback : raw;
  }

  bool get _verified => info['verifyStatus'] == 1 || info['verified'] == true;

  @override
  Widget build(BuildContext context) {
    final name = _text(info['name'], fallback: '未命名企业');
    final logo =
        resolveResourceUrl(
          _text(info['logoUrl'], fallback: ''),
          apiBaseUrl: AppConfig.apiBaseUrl,
        ) ??
        '';
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const ModulePageAppBar(
        title: '企业信息预览',
        backKey: Key('company-preview-back'),
      ),
      body: ListView(
        key: const PageStorageKey('company-preview-scroll'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            key: const Key('company-preview-card'),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.hairline, width: .6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .025),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _logoAvatar(name, logo),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            key: const Key('company-preview-name'),
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _badge(
                                _verified ? '已认证' : '未认证',
                                _verified
                                    ? AppColors.success
                                    : AppColors.textMuted,
                              ),
                              _badge('求职者可见', AppColors.interactive),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _fieldRow(
                  Icons.category_outlined,
                  '所属行业',
                  _text(info['industry']),
                ),
                _fieldRow(Icons.groups_outlined, '企业规模', _text(info['size'])),
                _fieldRow(
                  Icons.location_on_outlined,
                  '所在城市',
                  _text(info['city']),
                ),
                _fieldRow(Icons.map_outlined, '详细地址', _text(info['address'])),
                _fieldRow(
                  Icons.language_outlined,
                  '官网',
                  _text(info['website']),
                ),
                _fieldRow(
                  Icons.article_outlined,
                  '企业简介',
                  _text(info['intro']),
                  last: true,
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 12, 2, 0),
            child: Text(
              '以上为求职者视角预览，将展示在求职者的企业主页与岗位详情中；认证状态由平台审核维护。',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _logoAvatar(String name, String logo) {
    final fallback = Container(
      width: 56,
      height: 56,
      decoration: const BoxDecoration(
        color: AppColors.interactive,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '企' : name.substring(0, 1),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
    if (logo.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        logo,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        height: 1.2,
        fontWeight: FontWeight.w500,
        color: color,
      ),
    ),
  );

  Widget _fieldRow(
    IconData icon,
    String label,
    String value, {
    bool last = false,
  }) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: AppColors.textMuted),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 62,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: AppColors.textMuted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}
