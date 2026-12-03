import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'company_info_page.dart';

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

  static const _sections = ['部门管理', '成员管理', '通知模板', '集成配置'];

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('profile-enterprise-management'),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '企业管理',
          style: TextStyle(
            color: AppColors.ink,
            fontWeight: FontWeight.w600,
            fontSize: 17,
          ),
        ),
        const SizedBox(height: 16),
        _companyInfoEntry(context),
        const SizedBox(height: 12),
        Row(
          key: const Key('profile-management-row'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final name in _sections)
              Expanded(child: _managementEntry(context, name)),
          ],
        ),
      ],
    ),
  );

  Future<void> _openCompanyInfo(BuildContext context) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const CompanyInfoPage()));
  }

  Widget _companyInfoEntry(BuildContext context) => Material(
    color: AppColors.primarySoft,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      key: const Key('profile-company-info'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => _openCompanyInfo(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.business_outlined,
                color: AppColors.interactive,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '企业信息',
                    style: TextStyle(
                      color: AppColors.body,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    '查看与编辑求职者可见的企业资料',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.muted, size: 20),
          ],
        ),
      ),
    ),
  );

  Widget _managementEntry(BuildContext context, String name) => InkWell(
    key: ValueKey('profile-management-$name'),
    borderRadius: BorderRadius.circular(8),
    onTap: onOpenSection == null
        ? () => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(milliseconds: 1500),
              content: Text('$name功能开发中，请在 Web 端操作'),
            ),
          )
        : () => onOpenSection!(name),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              switch (name) {
                '部门管理' => Icons.apartment_outlined,
                '成员管理' => Icons.people_outline,
                '通知模板' => Icons.notifications_outlined,
                _ => Icons.tune_rounded,
              },
              color: AppColors.interactive,
              size: 26,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: AppColors.body),
          ),
        ],
      ),
    ),
  );
}
