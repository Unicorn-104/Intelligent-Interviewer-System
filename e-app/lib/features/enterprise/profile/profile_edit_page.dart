import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/media/gallery_saver.dart';
import '../../../theme/app_theme.dart';
import 'data/profile_data_source.dart';
import 'models/profile_view_data.dart';
import 'settings/settings_pages.dart';
import 'widgets/avatar_preview_page.dart';
import 'widgets/profile_avatar_view.dart';

/// 个人资料总览：微信式分组列表，逐项进入独立页面编辑，保存即生效。
class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({
    super.key,
    required this.profile,
    required this.onSave,
    required this.source,
    this.focusField,
  });
  final EnterpriseProfile profile;
  final ProfileDataSource source;
  final Future<void> Function(Map<String, Object?>) onSave;
  final String? focusField;
  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  late Map<String, Object?> _values;
  bool _changed = false, _leaving = false;
  String? _avatarUrl;

  @override
  void initState() {
    super.initState();
    _values = {...widget.profile.editable};
    final focus = widget.focusField;
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openField(focus);
      });
    }
  }

  String _text(String key) => '${_values[key] ?? ''}'.trim();

  String get _sexText => switch ('${_values['sex']}') {
    '0' => '男',
    '1' => '女',
    _ => '未填写',
  };

  Future<void> _commit(Map<String, Object?> patch) async {
    final body = <String, Object?>{..._values, ...patch};
    await widget.onSave(body);
    if (!mounted) return;
    setState(() {
      _values = body;
      _changed = true;
    });
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    Navigator.pop(context, _changed);
  }

  Future<void> _openAvatarPreview() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AvatarPreviewPage(
          title: '头像',
          name: widget.profile.name,
          imageUrl:
              _avatarUrl ?? widget.source.avatarUrl(widget.profile.avatar),
          onPickImage: _changeAvatar,
        ),
      ),
    );
  }

  Future<String?> _changeAvatar(AvatarPickSource source) async {
    final file = source == AvatarPickSource.camera
        ? await widget.source.captureAvatar()
        : await widget.source.pickAvatar();
    if (file == null) return null;
    final path = await widget.source.uploadAvatar(file);
    final url = widget.source.avatarUrl(path);
    if (url == null) {
      throw const AvatarActionException('头像地址无效，请刷新资料后重试');
    }
    if (mounted) {
      setState(() {
        _avatarUrl = url;
        _changed = true;
      });
    }
    return url;
  }

  Future<void> _openField(String field) async {
    switch (field) {
      case 'nickName':
        await _editText(
          field: 'nickName',
          title: '设置名字',
          maxLength: 30,
          required: true,
          validate: (value) => value.isEmpty ? '请填写姓名或昵称' : null,
        );
      case 'phonenumber':
        await _editText(
          field: 'phonenumber',
          title: '设置手机号',
          maxLength: 11,
          keyboard: TextInputType.phone,
          formatters: [FilteringTextInputFormatter.digitsOnly],
          validate: (value) =>
              value.isNotEmpty && !RegExp(r'^1[3-9]\d{9}$').hasMatch(value)
              ? '请输入有效的11位手机号'
              : null,
        );
      case 'email':
        final bound = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (_) => BindEmailPage(
              source: widget.source,
              initialEmail: _text('email'),
            ),
          ),
        );
        if (bound != null && mounted) {
          setState(() {
            _values = {..._values, 'email': bound};
            _changed = true;
          });
        }
      case 'sex':
        await _editSex();
    }
  }

  Future<void> _editText({
    required String field,
    required String title,
    required int maxLength,
    bool required = false,
    bool multiline = false,
    String? hint,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    String? Function(String value)? validate,
  }) async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _ProfileTextEditPage(
          title: title,
          initial: _text(field),
          maxLength: maxLength,
          multiline: multiline,
          hint: hint,
          keyboard: keyboard,
          formatters: formatters,
          validate: (input) {
            if (required && input.isEmpty) return '请填写姓名或昵称';
            return validate?.call(input);
          },
          onSubmit: (input) async {
            try {
              await _commit({field: input});
              return null;
            } catch (error) {
              return profileError(error);
            }
          },
        ),
      ),
    );
    if (value != null && mounted) setState(() {});
  }

  Future<void> _editSex() async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _ProfileSexEditPage(
          initial: '${_values['sex']}',
          onSubmit: (input) async {
            try {
              await _commit({'sex': input});
              return null;
            } catch (error) {
              return profileError(error);
            }
          },
        ),
      ),
    );
    if (value != null && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: AppColors.canvas,
        title: const Text(
          '个人资料',
          style: TextStyle(color: AppColors.ink, fontSize: 18),
        ),
        leading: IconButton(
          key: const Key('profile-edit-back'),
          tooltip: '返回',
          onPressed: _leave,
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
      ),
      body: ListView(
        key: const Key('profile-edit-scroll'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _group([
            _row(
              key: const Key('profile-avatar'),
              label: '头像',
              onTap: _openAvatarPreview,
              trailing: SizedBox(
                width: 40,
                height: 40,
                child: ProfileAvatarView(
                  name: widget.profile.name,
                  url:
                      _avatarUrl ??
                      widget.source.avatarUrl(widget.profile.avatar),
                  revision: _avatarUrl == null ? 0 : 1,
                  size: 40,
                ),
              ),
              valueGap: 4,
            ),
            _row(
              key: const Key('profile-edit-nickName'),
              label: '名字',
              value: _text('nickName'),
              onTap: () => _openField('nickName'),
            ),
            _row(
              key: const Key('profile-edit-sex'),
              label: '性别',
              value: _sexText,
              last: true,
              onTap: () => _openField('sex'),
            ),
          ]),
          _group([
            _row(
              key: const Key('profile-edit-phonenumber'),
              label: '手机号',
              value: _text('phonenumber').isEmpty
                  ? '未填写'
                  : _text('phonenumber'),
              muted: _text('phonenumber').isEmpty,
              onTap: () => _openField('phonenumber'),
            ),
            _row(
              key: const Key('profile-edit-email'),
              label: '邮箱',
              value: _text('email').isEmpty ? '未填写' : _text('email'),
              muted: _text('email').isEmpty,
              last: true,
              onTap: () => _openField('email'),
            ),
          ]),
          _group([
            _row(label: '登录账号', value: widget.profile.account, chevron: false),
            _row(
              label: '所属部门',
              value: widget.profile.department,
              chevron: false,
            ),
            _row(label: '职务', value: widget.profile.position, chevron: false),
            _row(
              label: '角色',
              value: widget.profile.role,
              chevron: false,
              last: true,
            ),
          ]),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Text(
              '身份信息由企业管理员维护，暂不支持自助修改。',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );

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
    bool muted = false,
    bool last = false,
    double valueGap = 8,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: muted ? AppColors.muted : AppColors.body,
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

/// 单项文本编辑页：微信「设置名字」样式，右上角完成即保存。
class _ProfileTextEditPage extends StatefulWidget {
  const _ProfileTextEditPage({
    required this.title,
    required this.initial,
    required this.maxLength,
    required this.onSubmit,
    this.multiline = false,
    this.hint,
    this.keyboard,
    this.formatters,
    this.validate,
  });
  final String title, initial;
  final int maxLength;
  final bool multiline;
  final String? hint;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final String? Function(String value)? validate;
  final Future<String?> Function(String value) onSubmit;
  @override
  State<_ProfileTextEditPage> createState() => _ProfileTextEditPageState();
}

class _ProfileTextEditPageState extends State<_ProfileTextEditPage> {
  late final _input = TextEditingController(text: widget.initial);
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
      Navigator.pop(context, value);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = profileError(error);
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
          key: const Key('profile-field-back'),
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
            key: const Key('profile-field-done'),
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
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Row(
              crossAxisAlignment: widget.multiline
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('profile-field-input'),
                    controller: _input,
                    onTapOutside: (_) =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                    enabled: !_saving,
                    maxLength: widget.maxLength,
                    maxLines: widget.multiline ? 5 : 1,
                    keyboardType: widget.multiline
                        ? TextInputType.multiline
                        : widget.keyboard,
                    inputFormatters: widget.formatters,
                    style: const TextStyle(color: AppColors.ink, fontSize: 16),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      hintText: widget.hint,
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _input,
                  builder: (_, value, _) => Text(
                    '${value.text.characters.length}/${widget.maxLength}',
                    key: const Key('profile-field-counter'),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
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
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ),
        ],
      ),
    ),
  );
}

/// 性别选择页：微信「设置性别」样式，选中后点完成保存。
class _ProfileSexEditPage extends StatefulWidget {
  const _ProfileSexEditPage({required this.initial, required this.onSubmit});
  final String initial;
  final Future<String?> Function(String value) onSubmit;
  @override
  State<_ProfileSexEditPage> createState() => _ProfileSexEditPageState();
}

class _ProfileSexEditPageState extends State<_ProfileSexEditPage> {
  late String _selected = widget.initial == '1' ? '1' : '0';
  bool _saving = false;
  String? _error;

  Future<void> _done() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final failure = await widget.onSubmit(_selected);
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
          _error = profileError(error);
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
          key: const Key('profile-sex-back'),
          tooltip: '返回',
          onPressed: _saving ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        title: const Text(
          '设置性别',
          style: TextStyle(color: AppColors.ink, fontSize: 18),
        ),
        actions: [
          TextButton(
            key: const Key('profile-sex-done'),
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
            child: Column(
              children: [
                for (final (index, label) in [(0, '男'), (1, '女')])
                  InkWell(
                    key: ValueKey('profile-sex-option-$index'),
                    onTap: _saving
                        ? null
                        : () => setState(() => _selected = '$index'),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: index == 0
                          ? const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: AppColors.hairline,
                                  width: .5,
                                ),
                              ),
                            )
                          : null,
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
                          if (_selected == '$index')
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
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ),
        ],
      ),
    ),
  );
}
