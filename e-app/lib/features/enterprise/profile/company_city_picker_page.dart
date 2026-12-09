import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import 'data/company_cities.dart';

String _saveErrorMessage(Object error) => switch (error) {
  ApiException() => error.message,
  FormatException() => error.message,
  _ => '企业信息保存失败，请稍后重试',
};

/// 所在城市多选页。
///
/// 交互参考城市商圈选择：三列城市网格、右侧字母索引、顶部搜索，
/// 选择结果先保存在本地草稿，点右上「完成」后统一提交。
class CompanyCityPickerPage extends StatefulWidget {
  const CompanyCityPickerPage({
    super.key,
    required this.initialSelected,
    required this.onSubmit,
    this.title = '设置所在城市',
    this.maxCities = 50,
    this.singleSelect = false,
  });

  final List<String> initialSelected;
  final Future<String?> Function(List<String> cities) onSubmit;
  final String title;
  final int maxCities;
  final bool singleSelect;

  @override
  State<CompanyCityPickerPage> createState() => _CompanyCityPickerPageState();
}

class _CompanyCityPickerPageState extends State<CompanyCityPickerPage> {
  static const _letters = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
  ];
  static const _sectionHeaderHeight = 42.0;
  static const _cityHeight = 56.0;
  static const _cityGap = 8.0;
  static const _sectionGap = 6.0;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  late final Set<String> _selected = {...widget.initialSelected};
  String _query = '';
  List<CompanyCity> _results = const [];
  bool _saving = false;
  bool _searchFocused = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocusChanged);
  }

  @override
  void dispose() {
    _searchFocus
      ..removeListener(_onSearchFocusChanged)
      ..dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (!mounted || _searchFocused == _searchFocus.hasFocus) return;
    setState(() => _searchFocused = _searchFocus.hasFocus);
  }

  List<_CitySection> get _sections => [
    for (final letter in _letters)
      if (companyCitySections[letter]!.isNotEmpty)
        _CitySection(letter, companyCitySections[letter]!),
  ];

  void _onSearchChanged(String value) {
    setState(() {
      _query = value.trim();
      _results = searchCompanyCities(value);
    });
  }

  void _toggleCity(CompanyCity city) {
    if (widget.singleSelect) {
      setState(() {
        if (_selected.contains(city.name)) {
          _selected.clear();
        } else {
          _selected
            ..clear()
            ..add(city.name);
        }
      });
      return;
    }
    if (_selected.contains(city.name)) {
      setState(() => _selected.remove(city.name));
      return;
    }
    if (_selected.length >= widget.maxCities) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('最多选择 ${widget.maxCities} 个城市')));
      return;
    }
    setState(() => _selected.add(city.name));
  }

  void _removeCity(String city) => setState(() => _selected.remove(city));

  void _clear() => setState(_selected.clear);

  double _offsetFor(String letter) {
    var offset = 4.0;
    for (final section in _sections) {
      if (section.letter == letter) return offset;
      final rows = (section.cities.length + 2) ~/ 3;
      offset +=
          _sectionHeaderHeight +
          rows * _cityHeight +
          (rows - 1) * _cityGap +
          _sectionGap;
    }
    return offset;
  }

  Future<void> _jumpTo(String letter) async {
    if (!_scroll.hasClients) return;
    final target = _offsetFor(letter)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    await _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final failure = await widget.onSubmit(_selected.toList());
      if (!mounted) return;
      if (failure != null) {
        setState(() {
          _error = failure;
          _saving = false;
        });
        return;
      }
      Navigator.pop(context, _selected.toList());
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
        leading: IconButton(
          key: const Key('company-city-back'),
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
            key: const Key('company-city-done'),
            onPressed: _saving ? null : _save,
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
                key: const Key('company-city-error'),
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ),
          Expanded(child: _query.isEmpty ? _cityList() : _searchList()),
          _selectedBar(),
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
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              child: TextField(
                key: const Key('company-city-search'),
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
                  hintText: '搜索城市名 / 拼音',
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
              key: const Key('company-city-search-clear'),
              onTap: () {
                _search.clear();
                _onSearchChanged('');
              },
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

  Widget _cityList() => LayoutBuilder(
    builder: (context, constraints) {
      final sections = _sections;
      final itemWidth = (constraints.maxWidth - 16 - 32 - 16) / 3;
      return Stack(
        children: [
          ListView.builder(
            key: const Key('company-city-list'),
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 32, 16),
            itemCount: sections.length,
            itemBuilder: (_, index) {
              final section = sections[index];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: _sectionHeaderHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        section.letter,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: _cityGap,
                    runSpacing: _cityGap,
                    children: [
                      for (final city in section.cities)
                        SizedBox(
                          width: itemWidth,
                          height: _cityHeight,
                          child: _cityTile(city),
                        ),
                    ],
                  ),
                  const SizedBox(height: _sectionGap),
                ],
              );
            },
          ),
          Positioned(right: 2, top: 8, bottom: 8, child: _alphabetRail()),
        ],
      );
    },
  );

  Widget _searchList() => LayoutBuilder(
    builder: (context, constraints) {
      if (_results.isEmpty) {
        return const Center(
          child: Text(
            '未找到相关城市',
            style: TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
        );
      }
      return GridView.builder(
        key: const Key('company-city-search-results'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisExtent: _cityHeight,
          crossAxisSpacing: _cityGap,
          mainAxisSpacing: _cityGap,
        ),
        itemCount: _results.length,
        itemBuilder: (_, index) => _cityTile(_results[index]),
      );
    },
  );

  Widget _cityTile(CompanyCity city) {
    final selected = _selected.contains(city.name);
    return InkWell(
      key: ValueKey('company-city-option-${city.name}'),
      onTap: _saving ? null : () => _toggleCity(city),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.interactive : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            city.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? AppColors.interactive : AppColors.ink,
              fontSize: 13.5,
              height: 1,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _alphabetRail() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final letter in _letters)
        GestureDetector(
          key: ValueKey('company-city-index-$letter'),
          behavior: HitTestBehavior.opaque,
          onTap: companyCitySections[letter]!.isEmpty
              ? null
              : () => _jumpTo(letter),
          child: SizedBox(
            width: 24,
            height: 13.5,
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  color: companyCitySections[letter]!.isEmpty
                      ? AppColors.hairline
                      : AppColors.interactive,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _selectedBar() => SafeArea(
    top: false,
    child: Container(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        border: Border(top: BorderSide(color: AppColors.hairline, width: .6)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Text(
            '已选 ${_selected.length}',
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _selected.isEmpty
                ? const Text(
                    '暂未选择城市',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final city in _selected)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _selectedChip(city),
                          ),
                      ],
                    ),
                  ),
          ),
          if (_selected.isNotEmpty)
            TextButton(
              key: const Key('company-city-clear'),
              onPressed: _saving ? null : _clear,
              child: const Text(
                '清除',
                style: TextStyle(color: AppColors.textMuted, fontSize: 14),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _selectedChip(String city) => Container(
    key: ValueKey('company-city-selected-$city'),
    height: 30,
    padding: const EdgeInsets.only(left: 10, right: 4),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          city,
          style: const TextStyle(color: AppColors.interactive, fontSize: 13),
        ),
        InkWell(
          key: ValueKey('company-city-remove-$city'),
          onTap: _saving ? null : () => _removeCity(city),
          borderRadius: BorderRadius.circular(12),
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: Icon(
              Icons.close_rounded,
              size: 15,
              color: AppColors.interactive,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CitySection {
  const _CitySection(this.letter, this.cities);

  final String letter;
  final List<CompanyCity> cities;
}
