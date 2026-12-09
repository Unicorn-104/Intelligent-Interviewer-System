import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// 岗位发布单选页：与设置企业规模保持一致的白底分组列表。
class JobOptionPickerPage<T> extends StatefulWidget {
  const JobOptionPickerPage({
    super.key,
    required this.title,
    required this.options,
    required this.initialValue,
    this.emptyHint = '暂无可选项',
  });

  final String title;
  final List<MapEntry<T, String>> options;
  final T? initialValue;
  final String emptyHint;

  @override
  State<JobOptionPickerPage<T>> createState() => _JobOptionPickerPageState<T>();
}

class _JobOptionPickerPageState<T> extends State<JobOptionPickerPage<T>> {
  late T? _selected =
      widget.options.any((item) => item.key == widget.initialValue)
      ? widget.initialValue
      : null;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      centerTitle: true,
      backgroundColor: AppColors.canvas,
      leading: IconButton(
        key: const Key('job-option-back'),
        tooltip: '返回',
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
      ),
      title: Text(
        widget.title,
        style: const TextStyle(color: AppColors.ink, fontSize: 18),
      ),
      actions: [
        TextButton(
          key: const Key('job-option-done'),
          onPressed: _selected == null
              ? null
              : () => Navigator.pop(context, _selected),
          child: Text(
            '完成',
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
    body: widget.options.isEmpty
        ? Center(
            child: Text(
              widget.emptyHint,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
          )
        : ListView(
            padding: const EdgeInsets.only(top: 8),
            children: [
              Container(
                color: AppColors.canvas,
                child: Column(
                  children: [
                    for (final (index, item) in widget.options.indexed)
                      InkWell(
                        key: ValueKey('job-option-${item.key}'),
                        onTap: () => setState(() => _selected = item.key),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 56),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: index == widget.options.length - 1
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
                                  item.value,
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontSize: 17,
                                  ),
                                ),
                              ),
                              if (_selected == item.key)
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
            ],
          ),
  );
}
