import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import 'data/company_industries.dart';

String _saveErrorMessage(Object error) => switch (error) {
  ApiException() => error.message,
  FormatException() => error.message,
  _ => '企业信息保存失败，请稍后重试',
};

/// 所属行业单选页。
///
/// 交互参考 BOSS 直聘的期望职位选择：左侧一级分类，右侧二级行业，
/// 顶部可搜索；选择先保存为本地草稿，点右上「完成」统一提交。
class CompanyIndustryPickerPage extends StatefulWidget {
  const CompanyIndustryPickerPage({
    super.key,
    required this.initialIndustry,
    required this.onSubmit,
  });

  final String initialIndustry;
  final Future<String?> Function(String industry) onSubmit;

  @override
  State<CompanyIndustryPickerPage> createState() =>
      _CompanyIndustryPickerPageState();
}

class _CompanyIndustryPickerPageState extends State<CompanyIndustryPickerPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _groupScroll = ScrollController();
  final _optionScroll = ScrollController();

  late String _selected;
  late int _activeGroup;
  String _query = '';
  bool _saving = false;
  bool _searchFocused = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = normalizeCompanyIndustry(widget.initialIndustry) ?? '';
    _activeGroup = _groupIndexFor(_selected);
    _searchFocus.addListener(_onSearchFocusChanged);
  }

  @override
  void dispose() {
    _searchFocus
      ..removeListener(_onSearchFocusChanged)
      ..dispose();
    _search.dispose();
    _groupScroll.dispose();
    _optionScroll.dispose();
    super.dispose();
  }

  int _groupIndexFor(String industry) {
    if (industry.isEmpty) return 0;
    final index = companyIndustryGroups.indexWhere(
      (group) => group.industries.contains(industry),
    );
    return index < 0 ? 0 : index;
  }

  void _onSearchFocusChanged() {
    if (!mounted || _searchFocused == _searchFocus.hasFocus) return;
    setState(() => _searchFocused = _searchFocus.hasFocus);
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value.trim());
  }

  void _selectGroup(int index) {
    if (_saving || index == _activeGroup) return;
    setState(() => _activeGroup = index);
    if (_optionScroll.hasClients) _optionScroll.jumpTo(0);
  }

  void _selectIndustry(String industry) {
    if (_saving) return;
    setState(() {
      _selected = industry;
      _activeGroup = _groupIndexFor(industry);
    });
  }

  void _clearSearch() {
    _search.clear();
    _onSearchChanged('');
  }

  Future<void> _save() async {
    if (_saving || _selected.isEmpty) return;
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
          _error = _saveErrorMessage(error);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          key: const Key('company-industry-back'),
          tooltip: '返回',
          onPressed: _saving ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        title: const Text(
          '设置所属行业',
          style: TextStyle(color: AppColors.ink, fontSize: 18),
        ),
        actions: [
          TextButton(
            key: const Key('company-industry-done'),
            onPressed: _saving || _selected.isEmpty ? null : _save,
            child: Text(
              _saving ? '保存中…' : '完成',
              style: TextStyle(
                color: _selected.isEmpty
                    ? AppColors.textMuted.withValues(alpha: .55)
                    : AppColors.interactive,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _searchBar(),
          if (_error != null)
            Container(
              width: double.infinity,
              color: AppColors.red.withValues(alpha: .06),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                _error!,
                key: const Key('company-industry-error'),
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ),
          Expanded(
            child: _query.isEmpty ? _industryBrowser() : _searchResultsView(),
          ),
        ],
      ),
    ),
  );

  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      height: 46,
      decoration: BoxDecoration(
        color: _searchFocused ? AppColors.canvas : AppColors.background,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: _searchFocused
              ? AppColors.interactive.withValues(alpha: .45)
              : Colors.transparent,
        ),
        boxShadow: _searchFocused
            ? [
                BoxShadow(
                  color: AppColors.interactive.withValues(alpha: .08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(
            Icons.search_rounded,
            size: 19,
            color: _searchFocused ? AppColors.interactive : AppColors.textMuted,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Theme(
              data: Theme.of(context).copyWith(
                inputDecorationTheme: const InputDecorationTheme(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              child: TextField(
                key: const Key('company-industry-search'),
                controller: _search,
                focusNode: _searchFocus,
                onChanged: _onSearchChanged,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                cursorColor: AppColors.interactive,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.2,
                  color: AppColors.ink,
                ),
                decoration: const InputDecoration.collapsed(
                  hintText: '搜索行业',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    height: 1.2,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
          if (_query.isNotEmpty) ...[
            const SizedBox(width: 3),
            InkWell(
              key: const Key('company-industry-search-clear'),
              onTap: _clearSearch,
              borderRadius: BorderRadius.circular(20),
              child: const Padding(
                padding: EdgeInsets.all(11),
                child: Icon(
                  Icons.cancel_rounded,
                  size: 18,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ] else
            const SizedBox(width: 16),
        ],
      ),
    ),
  );

  Widget _industryBrowser() => LayoutBuilder(
    builder: (context, constraints) {
      final railWidth = constraints.maxWidth < 360 ? 104.0 : 118.0;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: railWidth,
            color: AppColors.background,
            child: ListView.builder(
              key: const Key('company-industry-groups'),
              controller: _groupScroll,
              padding: const EdgeInsets.only(top: 4, bottom: 20),
              itemCount: companyIndustryGroups.length,
              itemBuilder: (_, index) => _groupTile(index),
            ),
          ),
          Expanded(
            child: ColoredBox(color: AppColors.canvas, child: _groupOptions()),
          ),
        ],
      );
    },
  );

  Widget _groupTile(int index) {
    final group = companyIndustryGroups[index];
    final active = index == _activeGroup;
    return InkWell(
      key: ValueKey('company-industry-group-${group.name}'),
      onTap: () => _selectGroup(index),
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.fromLTRB(13, 12, 10, 12),
        decoration: BoxDecoration(
          color: active ? AppColors.canvas : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: active ? AppColors.interactive : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        alignment: Alignment.centerLeft,
        child: Text(
          group.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            height: 1.25,
            color: active ? AppColors.interactive : AppColors.bodySoft,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _groupOptions() {
    final group = companyIndustryGroups[_activeGroup];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppColors.hairline, width: .5),
            ),
          ),
          child: Text(
            group.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: const Key('company-industry-options'),
            controller: _optionScroll,
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: group.industries.length,
            itemBuilder: (_, index) {
              final industry = group.industries[index];
              return _industryTile(
                industry: industry,
                key: ValueKey('company-industry-option-$industry'),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _industryTile({required String industry, required Key key}) {
    final selected = _selected == industry;
    return InkWell(
      key: key,
      onTap: () => _selectIndustry(industry),
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppColors.hairline, width: .5),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                industry,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.25,
                  color: selected ? AppColors.interactive : AppColors.ink,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            const SizedBox(width: 10),
            if (selected)
              const Icon(
                Icons.check_rounded,
                key: Key('company-industry-selected-check'),
                size: 19,
                color: AppColors.interactive,
              ),
          ],
        ),
      ),
    );
  }

  Widget _searchResultsView() {
    final results = searchCompanyIndustries(_query);
    if (results.isEmpty) {
      return const Center(
        child: Text(
          '未找到相关行业',
          style: TextStyle(color: AppColors.textMuted, fontSize: 14),
        ),
      );
    }
    return ListView.separated(
      key: const Key('company-industry-search-results'),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: results.length,
      separatorBuilder: (_, _) =>
          const Divider(height: .5, thickness: .5, color: AppColors.hairline),
      itemBuilder: (_, index) {
        final result = results[index];
        final selected = _selected == result.industry;
        return InkWell(
          key: ValueKey('company-industry-search-option-${result.industry}'),
          onTap: () => _selectIndustry(result.industry),
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        result.industry,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.25,
                          color: selected
                              ? AppColors.interactive
                              : AppColors.ink,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        result.primary,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (selected)
                  const Icon(
                    Icons.check_rounded,
                    size: 19,
                    color: AppColors.interactive,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
