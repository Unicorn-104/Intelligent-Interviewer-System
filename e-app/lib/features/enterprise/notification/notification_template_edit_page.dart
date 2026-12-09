import 'package:flutter/material.dart';

import '../../../api/notification_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import 'template_variables.dart';

/// 通知模板编辑页。
///
/// 页面只展示中文变量标签（如“候选人姓名”），保存时再还原为后端占位符；
/// 普通用户不需要理解 `${candidate_name}` 这类代码式写法。
class NotificationTemplateEditPage extends StatefulWidget {
  const NotificationTemplateEditPage({super.key, this.template});

  final Map<String, dynamic>? template;

  @override
  State<NotificationTemplateEditPage> createState() =>
      _NotificationTemplateEditPageState();
}

class _NotificationTemplateEditPageState
    extends State<NotificationTemplateEditPage> {
  static const _channels = <int, String>{1: '站内信', 2: '邮件', 3: '短信'};

  late final TextEditingController _title;
  late final TextEditingController _content;
  final FocusNode _contentFocus = FocusNode();
  late final String _initialTitle;
  late final String _initialContent;
  late final int _initialChannel;
  late int _channel;
  late final int? _id;
  late final int _status;
  late final List<TemplateVariable> _commonVariables;

  bool _saving = false;
  bool _allowPop = false;
  String? _titleError;
  String? _contentError;
  String? _saveError;

  bool get _isEdit => _id != null;

  bool get _dirty =>
      _title.text.trim() != _initialTitle ||
      _content.text.trim() != _initialContent ||
      _channel != _initialChannel;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _id = _int(template?['id']);
    _status = _int(template?['status']) ?? 1;
    _channel = _int(template?['channel']) ?? 1;
    _commonVariables = commonVariablesForCode(template?['code']?.toString());
    _initialChannel = _channel;
    _initialTitle = templateToFriendly(_text(template?['title']));
    _initialContent = templateToFriendly(_text(template?['content']));
    _title = TextEditingController(text: _initialTitle);
    _content = TextEditingController(text: _initialContent);
    _title.addListener(_onTextChanged);
    _content.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _title
      ..removeListener(_onTextChanged)
      ..dispose();
    _content
      ..removeListener(_onTextChanged)
      ..dispose();
    _contentFocus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (!mounted) return;
    setState(() {
      _titleError = null;
      _contentError = null;
      _saveError = null;
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final content = _content.text.trim();
    setState(() {
      _titleError = title.isEmpty ? '请填写模板标题' : null;
      _contentError = content.isEmpty ? '请填写通知正文' : null;
      _saveError = null;
    });
    if (title.isEmpty || content.isEmpty || _saving) return;

    setState(() => _saving = true);
    try {
      final backendTitle = friendlyToTemplate(title);
      final backendContent = friendlyToTemplate(content);
      if (_id == null) {
        await addNotificationTemplate(
          title: backendTitle,
          content: backendContent,
          channel: _channel,
        );
      } else {
        await editNotificationTemplate(
          _id,
          title: backendTitle,
          content: backendContent,
          channel: _channel,
          status: _status,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException ? error.message : '保存失败，请稍后重试';
      setState(() {
        _saveError = message;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
    }
  }

  Future<void> _confirmDiscard() async {
    if (_saving) return;
    if (!_dirty) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('放弃修改？'),
        content: const Text('当前模板还有未保存的内容，返回后这些修改会丢失。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('放弃修改'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  void _insertVariable(TemplateVariable variable) {
    final token = '【${variable.label}】';
    final value = _content.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final next = value.text.replaceRange(start, end, token);
    _content.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    _contentFocus.requestFocus();
  }

  Future<void> _showAllVariables() async {
    final groups = <String, List<TemplateVariable>>{};
    for (final variable in templateVariables) {
      groups.putIfAbsent(variable.group, () => []).add(variable);
    }
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.canvas,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * .72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '选择要插入的变量',
                style: TextStyle(
                  color: AppColors.brand,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '变量会自动替换为真实信息，不需要手动输入代码。',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final entry in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 6),
                        child: Text(
                          entry.key,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final variable in entry.value)
                            _variableChip(
                              variable,
                              key: ValueKey(
                                'template-variable-${variable.key}',
                              ),
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                _insertVariable(variable);
                              },
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop || (!_saving && !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: AppColors.pageBackground,
        appBar: ModulePageAppBar(
          title: _isEdit ? '编辑通知模板' : '新增通知模板',
          actions: [
            TextButton(
              key: const Key('template-save'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      '保存',
                      style: TextStyle(
                        color: AppColors.interactive,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _introCard(),
            const SizedBox(height: 14),
            _section(
              title: '模板标题',
              child: _field(
                key: const Key('template-title'),
                controller: _title,
                hint: '例如：面试通知：岗位名称',
                maxLength: 60,
                errorText: _titleError,
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: '通知正文',
              trailing: TextButton.icon(
                key: const Key('template-all-variables'),
                onPressed: _showAllVariables,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                label: const Text('全部变量'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                    key: const Key('template-content'),
                    controller: _content,
                    focusNode: _contentFocus,
                    hint: '输入通知正文，点击下方变量标签插入真实信息',
                    maxLines: 8,
                    minLines: 6,
                    maxLength: 1000,
                    errorText: _contentError,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '插入变量',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final variable in _commonVariables)
                        _variableChip(
                          variable,
                          key: ValueKey('template-variable-${variable.key}'),
                          onPressed: () => _insertVariable(variable),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '变量会显示为【候选人姓名】这样的中文标签，发送时自动替换。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _section(
              title: '发送渠道',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in _channels.entries)
                    _channelChip(entry.key, entry.value),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _previewCard(),
            if (_saveError != null) ...[
              const SizedBox(height: 10),
              Text(
                _saveError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _variableChip(
    TemplateVariable variable, {
    required Key key,
    required VoidCallback onPressed,
  }) => ActionChip(
    key: key,
    label: Text(variable.label),
    onPressed: onPressed,
    backgroundColor: const Color(0xFFF3F8FF),
    side: const BorderSide(color: Color(0xFFDCE9FC)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    labelStyle: const TextStyle(
      color: AppColors.interactive,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  Widget _channelChip(int value, String label) {
    final selected = _channel == value;
    return ChoiceChip(
      key: ValueKey('template-channel-$value'),
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _channel = value),
      selectedColor: AppColors.interactive,
      backgroundColor: AppColors.canvas,
      checkmarkColor: Colors.white,
      side: BorderSide(
        color: selected ? AppColors.interactive : AppColors.hairline,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _introCard() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFFEAF2FF), Color(0xFFF7FAFF)],
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.hairline),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.auto_awesome_outlined,
          color: AppColors.interactive,
          size: 20,
        ),
        SizedBox(width: 9),
        Expanded(
          child: Text(
            '不需要写代码。点击“插入变量”标签，系统会在发送时自动换成候选人、岗位和面试等真实信息。',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.55,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _section({
    required String title,
    required Widget child,
    Widget? trailing,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.brand,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String hint,
    FocusNode? focusNode,
    int maxLength = 1000,
    int? maxLines = 1,
    int? minLines,
    String? errorText,
  }) => TextField(
    key: key,
    controller: controller,
    focusNode: focusNode,
    maxLength: maxLength,
    maxLines: maxLines,
    minLines: minLines,
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    style: const TextStyle(
      color: AppColors.textPrimary,
      fontSize: 14,
      height: 1.5,
    ),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
      errorText: errorText,
      filled: true,
      fillColor: AppColors.fieldBackground,
      counterStyle: const TextStyle(color: AppColors.textMuted, fontSize: 10),
      contentPadding: const EdgeInsets.all(12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.interactive, width: 1.2),
      ),
    ),
  );

  Widget _previewCard() {
    final title = friendlySample(_title.text.trim());
    final content = friendlySample(_content.text.trim());
    return Container(
      key: const Key('template-preview'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                color: AppColors.interactive,
                size: 18,
              ),
              SizedBox(width: 7),
              Text(
                '效果预览',
                style: TextStyle(
                  color: AppColors.brand,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Spacer(),
              Text(
                '示例数据',
                style: TextStyle(color: AppColors.textMuted, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F8FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFDCE9FC)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? '模板标题会显示在这里' : title,
                  style: TextStyle(
                    color: title.isEmpty
                        ? AppColors.textMuted
                        : AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  content.isEmpty ? '通知正文会显示在这里' : content,
                  style: TextStyle(
                    color: content.isEmpty
                        ? AppColors.textMuted
                        : AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int? _int(Object? value) => int.tryParse('$value');

  String _text(Object? value) => value?.toString().trim() ?? '';
}
