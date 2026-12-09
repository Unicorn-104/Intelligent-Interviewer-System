import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'company_info_page.dart';
import 'widgets/profile_feature_grid.dart';

/// 保留旧页面入口，企业管理概览同时复用于“我的”主页。
class EnterpriseSettingsPage extends StatelessWidget {
  const EnterpriseSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('企业设置')),
    body: const SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: EnterpriseManagementPanel(),
    ),
  );
}

/// 企业管理入口只负责导航，不在每次“我的”页重建时请求统计数据。
class EnterpriseManagementPanel extends StatelessWidget {
  const EnterpriseManagementPanel({super.key, this.onOpenSection});

  final ValueChanged<String>? onOpenSection;

  static const _sections = ['部门管理', '招聘团队', '通知模板', '集成配置'];

  @override
  Widget build(BuildContext context) => ProfileSectionCard(
    key: const Key('profile-enterprise-management'),
    title: '企业管理',
    children: [
      _companyInfoEntry(context),
      const SizedBox(height: 16),
      ProfileFeatureGrid(
        key: const Key('profile-management-row'),
        entries: [
          for (final (index, name) in _sections.indexed)
            ProfileFeatureEntry(
              key: ValueKey('profile-management-$name'),
              label: name,
              feature: ProfileFeature.values[index + 1],
              onTap: () => _openSection(context, name),
            ),
        ],
      ),
    ],
  );

  Future<void> _openCompanyInfo(BuildContext context) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const CompanyInfoPage()));
  }

  Widget _companyInfoEntry(BuildContext context) => Material(
    color: AppColors.profileSky,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      key: const Key('profile-company-info'),
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openCompanyInfo(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            const ProfileFeatureIcon(feature: ProfileFeature.company, size: 58),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '企业信息',
                    style: TextStyle(
                      color: AppColors.brandDeep,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '查看与编辑求职者可见的企业资料',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.brand,
              size: 23,
            ),
          ],
        ),
      ),
    ),
  );

  void _openSection(BuildContext context, String name) {
    if (onOpenSection != null) {
      onOpenSection!(name);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1500),
          content: Text('$name功能开发中，请在 Web 端操作'),
        ),
      );
    }
  }
}
