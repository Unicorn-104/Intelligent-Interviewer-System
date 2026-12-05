import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../data/member_management_data_source.dart';

Future<T?> showMemberSheet<T>(BuildContext context, Widget child) =>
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

class MemberInviteSheet extends StatefulWidget {
  const MemberInviteSheet({
    super.key,
    required this.onInvite,
    this.roles = memberRoles,
  });
  final Map<int, String> roles;
  final Future<Map<String, dynamic>> Function(Map<String, Object?>) onInvite;
  @override
  State<MemberInviteSheet> createState() => _MemberInviteSheetState();
}

class _MemberInviteSheetState extends State<MemberInviteSheet> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final field in ['userName', 'nickName', 'email', 'dept'])
      field: TextEditingController(),
  };
  int _role = 102;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onInvite({
        'userName': _fields['userName']!.text.trim(),
        'nickName': _fields['nickName']!.text.trim(),
        'email': _optional(_fields['email']!.text),
        'dept': _optional(_fields['dept']!.text),
        'roleId': _role,
      });
      if (mounted) Navigator.pop(context, result);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = memberFailure(error);
        });
      }
    }
  }

  String? _optional(String value) => value.trim().isEmpty ? null : value.trim();
  @override
  Widget build(BuildContext context) => MemberSheetFrame(
    title: '添加成员',
    busy: _busy,
    actions: _actions(
      context,
      _busy,
      _save,
      key: const Key('enterprise-member-invite-submit'),
      label: '添加成员',
    ),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field('userName', '登录账号', '请输入登录账号', required: true),
          _field('nickName', '姓名', '请输入成员姓名', required: true),
          _field('email', '邮箱', '请输入邮箱（选填）'),
          _field('dept', '所属部门', '请输入部门名称（选填）'),
          const Text(
            '角色',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.brandDeep,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            key: const Key('member-invite-role'),
            initialValue: _role,
            isExpanded: true,
            decoration: _decoration(null),
            items: [
              for (final role in widget.roles.entries)
                DropdownMenuItem(value: role.key, child: Text(role.value)),
            ],
            onChanged: _busy
                ? null
                : (role) => setState(() => _role = role ?? 102),
          ),
          if (_error != null) _errorNotice(_error!),
        ],
      ),
    ),
  );
  Widget _field(
    String field,
    String label,
    String hint, {
    bool required = false,
  }) => Padding(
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
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          key: ValueKey('member-invite-$field'),
          controller: _fields[field],
          enabled: !_busy,
          keyboardType: field == 'email'
              ? TextInputType.emailAddress
              : TextInputType.text,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: _decoration(hint),
          validator: required
              ? (value) =>
                    value == null || value.trim().isEmpty ? '请填写$label' : null
              : null,
        ),
      ],
    ),
  );
}

class MemberSheetFrame extends StatelessWidget {
  const MemberSheetFrame({
    super.key,
    required this.title,
    required this.busy,
    required this.child,
    required this.actions,
  });
  final String title;
  final bool busy;
  final Widget child, actions;
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height =
        media.size.height - media.viewInsets.bottom - media.padding.vertical;
    final short = height < 360;
    return PopScope(
      canPop: !busy,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: (height - 16).clamp(120.0, 920.0),
        ),
        child: Padding(
          padding: EdgeInsets.all(short ? 12 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!short) ...[
                Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.messagesDivider,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppColors.brandDeep,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 22),
                  ),
                ],
              ),
              SizedBox(height: short ? 6 : 16),
              Flexible(child: SingleChildScrollView(child: child)),
              SizedBox(height: short ? 8 : 20),
              actions,
            ],
          ),
        ),
      ),
    );
  }
}

Widget _actions(
  BuildContext context,
  bool busy,
  VoidCallback? save, {
  required Key key,
  String label = '确定',
}) => Row(
  children: [
    Expanded(
      child: OutlinedButton(
        onPressed: busy ? null : () => Navigator.pop(context),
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
        key: key,
        onPressed: busy ? null : save,
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.canvas,
                ),
              )
            : Text(label),
      ),
    ),
  ],
);

Widget _errorNotice(String error) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: Text(
    error,
    style: const TextStyle(fontSize: 13, color: AppColors.error),
  ),
);

InputDecoration _decoration(String? hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: AppColors.memberBackground,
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
