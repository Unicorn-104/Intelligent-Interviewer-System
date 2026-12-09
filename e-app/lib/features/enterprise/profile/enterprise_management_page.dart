import 'package:flutter/material.dart';

import '../../../api/notification_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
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
                  onPressed: () => _showTemplateForm(),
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
    if (_templates.isEmpty)
      _emptyCard('暂无通知模板，请点击右上角新增模板')
    else
      for (final template in _templates) _templateCard(template),
  ]);

  Widget _templateCard(Map<String, dynamic> template) {
    final id = _int(template['id']);
    final readonly =
        template['readonly'] == true || _int(template['readonly']) == 1;
    final enabled = _int(template['status']) == 1;
    final busy = id != null && _busyTemplateId == id;
    final system =
        template['system'] == true || _int(template['system']) == 1;
    final scene = switch ('${template['scene'] ?? ''}') {
      'interview_invite' => '面试通知',
      'interview_remind' => '面试提醒',
      _ => null,
    };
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
                  _text(template['title'], fallback: '未命名模板'),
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
            _text(template['content'], fallback: '暂无正文'),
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
                    : () => _showTemplateForm(template: template),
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

  Future<void> _showTemplateForm({Map<String, dynamic>? template}) async {
    final title = TextEditingController(
      text: _text(template?['title'], fallback: ''),
    );
    final content = TextEditingController(
      text: _text(template?['content'], fallback: ''),
    );
    var channel = _int(template?['channel']) ?? 1;
    final id = _int(template?['id']);
    final status = _int(template?['status']) ?? 1;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(template == null ? '新增模板' : '编辑模板'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dialogField(title, '模板标题', '如：面试提醒：\${position_name}'),
                _dialogField(
                  content,
                  '模板正文',
                  '支持 \${candidate_name} 等变量占位符',
                  maxLines: 5,
                ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '可用变量：\${candidate_name}、\${company_name}、\${position_name}、'
                    '\${stage_name}、\${interview_time}、\${meeting_url}、'
                    '\${reminder_lead_minutes}',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ),
                DropdownButtonFormField<int>(
                  value: channel,
                  decoration: const InputDecoration(labelText: '发送渠道'),
                  items: [
                    for (final entry in _channels.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => channel = value ?? 1),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('enterprise-template-save'),
              onPressed: () async {
                if (title.text.trim().isEmpty || content.text.trim().isEmpty) {
                  _message('模板标题与内容不能为空');
                  return;
                }
                try {
                  if (id == null) {
                    await addNotificationTemplate(
                      title: title.text.trim(),
                      content: content.text.trim(),
                      channel: channel,
                    );
                  } else {
                    await editNotificationTemplate(
                      id,
                      title: title.text.trim(),
                      content: content.text.trim(),
                      channel: channel,
                      status: status,
                    );
                  }
                  if (context.mounted) Navigator.pop(dialogContext, true);
                } catch (error) {
                  _message(_friendlyError(error));
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    content.dispose();
    if (result == true && mounted) {
      await _load();
      _message('模板已保存');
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

  Widget _dialogField(
    TextEditingController controller,
    String label,
    String hint, {
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      maxLines: maxLines,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );

  int? _int(Object? value) => int.tryParse('$value');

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
