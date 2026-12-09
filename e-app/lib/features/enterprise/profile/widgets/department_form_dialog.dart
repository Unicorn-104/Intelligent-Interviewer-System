import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../theme/app_theme.dart';
import 'department_tree.dart';

Future<T?> showDepartmentSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: AppColors.canvas,
      constraints: const BoxConstraints(maxWidth: 600),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(top: false, child: child),
      ),
    );

/// Uses the existing name-based leader field and the existing department APIs.
class DepartmentFormSheet extends StatefulWidget {
  const DepartmentFormSheet({
    super.key,
    required this.departments,
    this.department,
    this.parentId,
    required this.onSave,
  });
  final List<Map<String, dynamic>> departments;
  final Map<String, dynamic>? department;
  final int? parentId;
  final Future<void> Function(Map<String, Object?> fields) onSave;
  @override
  State<DepartmentFormSheet> createState() => _DepartmentFormSheetState();
}

class _DepartmentFormSheetState extends State<DepartmentFormSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _leader, _order;
  late int _parent, _status;
  bool _saving = false;
  String? _error;
  bool get _editing => widget.department != null;

  @override
  void initState() {
    super.initState();
    final d = widget.department;
    _name = TextEditingController(text: departmentText(d?['name'], ''));
    _leader = TextEditingController(text: departmentText(d?['leader'], ''));
    _order = TextEditingController(
      text: '${departmentId(d?['orderNum']) ?? 0}',
    );
    _parent = departmentId(d?['parentId']) ?? widget.parentId ?? 0;
    if (!_editing &&
        !widget.departments.any((d) => departmentId(d['id']) == _parent)) {
      _parent = 0;
    }
    _status = departmentId(d?['status']) ?? 1;
    if (_status != 0 && _status != 1) _status = 1;
  }

  @override
  void dispose() {
    _name.dispose();
    _leader.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        'parentId': _parent,
        'name': _name.text.trim(),
        'leader': _leader.text.trim().isEmpty ? null : _leader.text.trim(),
        'orderNum': int.parse(_order.text),
        if (_editing) 'status': _status,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is ApiException ? error.message : '保存失败，请稍后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final shortViewport = media.size.height - media.viewInsets.bottom < 360;
    final branches = departmentBranches(widget.departments);
    final parentExists = branches.any((d) => d.id == _parent);
    final parentLabel = _parent == 0
        ? '无（设为一级部门）'
        : departmentText(
            branches.where((d) => d.id == _parent).firstOrNull?.data['name'],
            '原上级部门',
          );
    return PopScope(
      canPop: !_saving,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight:
              (media.size.height -
                      media.viewInsets.bottom -
                      media.padding.top -
                      media.padding.bottom -
                      20)
                  .clamp(120.0, 900.0),
        ),
        child: Padding(
          padding: EdgeInsets.all(shortViewport ? 12 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!shortViewport) ...[
                Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.messagesDivider,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.account_tree_outlined,
                      size: 21,
                      color: AppColors.interactive,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _editing ? '编辑部门' : '新增部门',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        color: AppColors.brandDeep,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, false),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 22,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              SizedBox(height: shortViewport ? 8 : 20),
              Flexible(
                child: SingleChildScrollView(
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          '部门名称',
                          TextFormField(
                            key: const Key('department-name'),
                            controller: _name,
                            enabled: !_saving,
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            decoration: _decoration('请输入部门名称'),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? '请输入部门名称'
                                : null,
                          ),
                          required: true,
                        ),
                        _field(
                          '上级部门',
                          _editing
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.fieldBackground,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.hairline,
                                    ),
                                  ),
                                  child: Text(
                                    parentLabel,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                )
                              : DropdownButtonFormField<int>(
                                  key: const Key('department-parent'),
                                  initialValue: parentExists ? _parent : 0,
                                  isExpanded: true,
                                  decoration: _decoration(null),
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 0,
                                      child: Text('无（设为一级部门）'),
                                    ),
                                    for (final branch in branches)
                                      if (branch.id != null && branch.id != 0)
                                        DropdownMenuItem(
                                          value: branch.id,
                                          child: Text(
                                            '${'　' * branch.depth}${departmentText(branch.data['name'])}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                  ],
                                  onChanged: _saving
                                      ? null
                                      : (value) => setState(
                                          () => _parent = value ?? 0,
                                        ),
                                ),
                        ),
                        _field(
                          '负责人',
                          TextFormField(
                            key: const Key('department-leader'),
                            controller: _leader,
                            enabled: !_saving,
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            decoration: _decoration('请输入负责人姓名（选填）'),
                          ),
                        ),
                        _field(
                          '显示顺序',
                          TextFormField(
                            key: const Key('department-order'),
                            controller: _order,
                            enabled: !_saving,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            decoration: _decoration('请输入显示顺序'),
                            validator: (value) =>
                                int.tryParse(value ?? '') == null
                                ? '请输入有效的顺序数字'
                                : null,
                          ),
                        ),
                        _field(
                          '状态',
                          _editing
                              ? Wrap(
                                  spacing: 12,
                                  runSpacing: 8,
                                  children: [
                                    for (final item in [(1, '启用'), (0, '停用')])
                                      ChoiceChip(
                                        label: Text(item.$2),
                                        selected: _status == item.$1,
                                        onSelected: _saving
                                            ? null
                                            : (_) => setState(
                                                () => _status = item.$1,
                                              ),
                                        selectedColor: AppColors.primarySoft,
                                        checkmarkColor: AppColors.interactive,
                                        side: BorderSide(
                                          color: _status == item.$1
                                              ? AppColors.publishBorder
                                              : AppColors.hairline,
                                        ),
                                      ),
                                  ],
                                )
                              : const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Chip(
                                    avatar: Icon(
                                      Icons.check_circle_rounded,
                                      size: 16,
                                      color: AppColors.success,
                                    ),
                                    label: Text('启用'),
                                    backgroundColor: AppColors.homeGreenSoft,
                                    side: BorderSide.none,
                                  ),
                                ),
                        ),
                        if (_error != null)
                          Container(
                            key: const Key('department-save-error'),
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: AppColors.error,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('enterprise-department-save'),
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.canvas,
                              ),
                            )
                          : const Text('确定'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(String label, Widget child, {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            children: [
              if (required)
                const TextSpan(
                  text: '* ',
                  style: TextStyle(color: AppColors.error),
                ),
              TextSpan(text: label),
            ],
          ),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.body,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );

  InputDecoration _decoration(String? hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: AppColors.fieldBackground,
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
    hintStyle: const TextStyle(color: AppColors.homeMuted, fontSize: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.messagesDivider),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.messagesDivider),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.interactive),
    ),
  );
}
