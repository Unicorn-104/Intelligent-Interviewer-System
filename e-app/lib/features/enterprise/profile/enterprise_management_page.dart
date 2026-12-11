import 'package:flutter/material.dart';

import '../../../api/notification_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import '../notification/notification_template_edit_page.dart';
import '../notification/template_variables.dart';
import 'department_management_page.dart';
import 'member_management_page.dart';

enum EnterpriseManagementSection { departments, members, templates }

class EnterpriseManagementPage extends StatefulWidget {
  const EnterpriseManagementPage({super.key, required this.section});

  final EnterpriseManagementSection section;

  @override
  State<EnterpriseManagementPage> createState() =>
      _EnterpriseManagementPageState();
}

class _EnterpriseManagementPageState extends State<EnterpriseManagementPage> {
  static const _channels = <int, String>{1: '站内信', 2: '邮件', 3: '短信'};

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _templates = const [];
  int? _busyTemplateId;

  String get _title => switch (widget.section) {
    EnterpriseManagementSection.departments => '部门管理',
    EnterpriseManagementSection.members => '招聘团队',
    EnterpriseManagementSection.templates => '通知模板',
  };

  IconData get _icon => switch (widget.section) {
    EnterpriseManagementSection.departments => Icons.apartment_outlined,
    EnterpriseManagementSection.members => Icons.people_outline,
    EnterpriseManagementSection.templates => Icons.notifications_outlined,
  };

  @override
  void initState() {
    super.initState();
    if (widget.section == EnterpriseManagementSection.templates) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      switch (widget.section) {
        case EnterpriseManagementSection.departments:
          break;
        case EnterpriseManagementSection.members:
          break;
        case EnterpriseManagementSection.templates:
          _templates = await listNotificationTemplates();
      }
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.section == EnterpriseManagementSection.departments
      ? const DepartmentManagementPage()
      : widget.section == EnterpriseManagementSection.members
      ? const MemberManagementPage()
      : Scaffold(
          backgroundColor:
              widget.section == EnterpriseManagementSection.departments
              ? AppColors.profileBackground
              : AppColors.background,
          appBar: ModulePageAppBar(
            title: _title,
            actions: [
              if (!_loading &&
                  widget.section == EnterpriseManagementSection.templates)
                IconButton(
                  key: const Key('enterprise-management-add'),
                  tooltip: '新增模板',
                  onPressed: () => _openTemplateEditor(),
                  icon: const Icon(Icons.add, color: AppColors.interactive),
                ),
              const SizedBox(width: 6),
            ],
          ),
          body: _body(),
        );

  Widget _body() {
    if (_loading) return const SkeletonList(rows: 4);
    if (_error != null) {
      return PageMessage(
        icon: _icon,
        title: '$_title加载失败',
        message: _error!,
        onAction: _load,
      );
    }
    return switch (widget.section) {
      EnterpriseManagementSection.departments => const SizedBox.shrink(),
      EnterpriseManagementSection.members => const SizedBox.shrink(),
      EnterpriseManagementSection.templates => _templatesBody(),
    };
  }

  Widget _scroll(List<Widget> children) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: children,
    ),
  );

  Widget _templatesBody() => _scroll([
    if (_templates.isNotEmpty) _templateListHint(),
    if (_templates.isEmpty)
      _emptyCard('暂无通知模板，请点击右上角新增模板')
    else
      for (final template in _templates) _templateCard(template),
  ]);

  Widget _templateListHint() => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF2FF),
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.lightbulb_outline_rounded,
          size: 16,
          color: AppColors.interactive,
        ),
        SizedBox(width: 7),
        Expanded(
          child: Text(
            '卡片展示的是示例效果；实际发送时会自动替换为候选人和岗位的真实信息。',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _templateCard(Map<String, dynamic> template) {
    final id = _int(template['id']);
    final readonly =
        template['readonly'] == true || _int(template['readonly']) == 1;
    final enabled = _int(template['status']) == 1;
    final busy = id != null && _busyTemplateId == id;
    final system = template['system'] == true || _int(template['system']) == 1;
    final scene = switch ('${template['scene'] ?? ''}') {
      'interview_invite' => '面试通知',
      'interview_remind' => '面试提醒',
      _ => null,
    };
    final displayTitle = _previewOr(
      templateSample(_text(template['title'], fallback: '')),
      '未命名模板',
    );
    final displayContent = _previewOr(
      templateSample(_text(template['content'], fallback: '')),
      '暂无正文',
    );
    return Container(
      key: ValueKey('enterprise-template-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.description_outlined,
                color: AppColors.interactive,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.brand,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (scene != null) _tag(scene),
              if (readonly) _tag('平台'),
              const SizedBox(width: 6),
              _statusBadge(enabled ? '已启用' : '已停用', enabled),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            displayContent,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '渠道：${_channels[_int(template['channel'])] ?? '站内信'}',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              TextButton(
                key: ValueKey('enterprise-template-edit-$id'),
                onPressed: busy || id == null
                    ? null
                    : () => _openTemplateEditor(template),
                child: const Text('编辑'),
              ),
              if (!readonly) ...[
                TextButton(
                  key: ValueKey('enterprise-template-toggle-$id'),
                  onPressed: busy || id == null
                      ? null
                      : () => _toggleTemplate(template),
                  child: Text(enabled ? '停用' : '启用'),
                ),
                if (!system)
                  TextButton(
                    key: ValueKey('enterprise-template-delete-$id'),
                    onPressed: busy || id == null
                        ? null
                        : () => _deleteTemplate(id),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.error,
                    ),
                    child: const Text('删除'),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openTemplateEditor([Map<String, dynamic>? template]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => NotificationTemplateEditPage(template: template),
      ),
    );
    if (saved == true && mounted) {
      await _load();
      _message(template == null ? '模板已创建' : '模板已保存');
    }
  }

  Future<void> _toggleTemplate(Map<String, dynamic> template) async {
    final id = _int(template['id']);
    if (id == null) return;
    setState(() => _busyTemplateId = id);
    try {
      await editNotificationTemplate(
        id,
        title: _text(template['title'], fallback: ''),
        content: _text(template['content'], fallback: ''),
        channel: _int(template['channel']) ?? 1,
        status: _int(template['status']) == 1 ? 0 : 1,
      );
      await _load();
      _message('模板状态已更新');
    } catch (error) {
      _message(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _busyTemplateId = null);
    }
  }

  Future<void> _deleteTemplate(int id) async {
    final confirmed = await _confirm('删除模板', '确认删除这个通知模板吗？删除后不可恢复。');
    if (confirmed != true) return;
    setState(() => _busyTemplateId = id);
    try {
      await removeNotificationTemplate(id);
      await _load();
      _message('模板已删除');
    } catch (error) {
      _message(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _busyTemplateId = null);
    }
  }

  Future<bool?> _confirm(String title, String message) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('确认'),
        ),
      ],
    ),
  );

  Widget _statusBadge(String label, bool enabled) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: enabled ? AppColors.primarySoft : AppColors.hairline,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: enabled ? AppColors.interactive : AppColors.textMuted,
        fontSize: 11,
      ),
    ),
  );

  Widget _tag(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      label,
      style: const TextStyle(color: AppColors.interactive, fontSize: 10),
    ),
  );

  Widget _emptyCard(String message) => Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.textMuted),
    ),
  );

  int? _int(Object? value) => int.tryParse('$value');

  String _previewOr(String value, String fallback) {
    final text = value.trim();
    return text.isEmpty ? fallback : text;
  }

  String _text(Object? value, {String fallback = '未填写'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  String _friendlyError(Object error) =>
      error is ApiException ? error.message : '请求失败，请稍后重试';

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 1500),
        content: Text(message),
      ),
    );
  }
}
