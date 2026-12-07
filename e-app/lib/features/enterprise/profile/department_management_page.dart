import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import 'data/department_data_source.dart';
import 'widgets/department_form_dialog.dart';
import 'widgets/department_sheets.dart';
import 'widgets/department_tree.dart';
import 'widgets/department_directory_layout.dart';
import 'department_detail_page.dart';

class DepartmentManagementPage extends StatefulWidget {
  const DepartmentManagementPage({
    super.key,
    this.source = const DepartmentDataSource(),
  });
  final DepartmentDataSource source;
  @override
  State<DepartmentManagementPage> createState() =>
      _DepartmentManagementPageState();
}

class _DepartmentManagementPageState extends State<DepartmentManagementPage> {
  late final _controller = DepartmentDirectoryController(widget.source);
  final _search = TextEditingController();
  DepartmentFilter _filter = (field: 'all', status: null);
  @override
  void initState() {
    super.initState();
    _controller.refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _filterDepartments() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showDepartmentSheet<DepartmentFilter>(
      context,
      DepartmentFilterSheet(filter: _filter),
    );
    if (mounted && result != null) setState(() => _filter = result);
  }

  void _open(Map<String, dynamic> department) {
    FocusManager.instance.primaryFocus?.unfocus();
    final id = departmentId(department['id']);
    if (id == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DepartmentDetailPage(
          id: id,
          controller: _controller,
          rootRoute: ModalRoute.of(context)!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final directory = DepartmentDirectory(_controller.departments);
      final roots = directory.roots;
      final scope =
          roots.length == 1 &&
              directory
                  .children(departmentId(roots.single['id']) ?? 0)
                  .isNotEmpty
          ? roots.single
          : null;
      final searching =
          _search.text.trim().isNotEmpty || _filter.status != null;
      final rows = searching
          ? directory.search(
              _search.text,
              field: _filter.field,
              status: _filter.status,
            )
          : scope == null
          ? roots
          : directory.children(departmentId(scope['id'])!);
      return Scaffold(
        backgroundColor: AppColors.profileBackground,
        appBar: departmentAppBar('部门管理'),
        floatingActionButton: _controller.loaded
            ? FloatingActionButton(
                key: const Key('enterprise-management-add'),
                tooltip: '新增部门',
                backgroundColor: AppColors.interactive,
                foregroundColor: AppColors.canvas,
                onPressed: () => showDepartmentEditor(context, _controller),
                child: const Icon(Icons.add_rounded),
              )
            : null,
        body: DepartmentDirectoryBackground(
          child: _content(directory, scope, rows, searching),
        ),
      );
    },
  );

  Widget _content(
    DepartmentDirectory directory,
    Map<String, dynamic>? scope,
    List<Map<String, dynamic>> rows,
    bool searching,
  ) {
    if (!_controller.loaded) {
      if (_controller.error != null) {
        return PageMessage(
          icon: Icons.account_tree_outlined,
          title: '部门加载失败',
          message: _controller.error!,
          onAction: _controller.refresh,
        );
      }
      return const SkeletonList(rows: 6);
    }
    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DepartmentOverview(data: _controller.overview),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('department-search'),
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          decoration: InputDecoration(
                            hintText: _filter.field == 'leader'
                                ? '搜索负责人'
                                : _filter.field == 'name'
                                ? '搜索部门名称'
                                : '搜索部门名称 / 负责人',
                            hintStyle: const TextStyle(
                              fontSize: 13,
                              color: AppColors.homeMuted,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 21,
                              color: AppColors.homeMuted,
                            ),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: '清空搜索',
                                    onPressed: () {
                                      _search.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                            filled: true,
                            fillColor: AppColors.canvas,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.messagesDivider,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.messagesDivider,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 13,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        key: const Key('department-filter'),
                        tooltip: '筛选部门',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.canvas,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        onPressed: _filterDepartments,
                        icon: Badge(
                          isLabelVisible:
                              _filter.status != null || _filter.field != 'all',
                          backgroundColor: AppColors.interactive,
                          smallSize: 6,
                          child: const Icon(
                            Icons.tune_rounded,
                            size: 21,
                            color: AppColors.brand,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_controller.error != null)
                    DepartmentReloadNotice(controller: _controller),
                  const SizedBox(height: 16),
                  if (_controller.departments.isNotEmpty &&
                      !searching &&
                      scope != null) ...[
                    Material(
                      color: AppColors.profileSky,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: const Key('department-company'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _open(scope),
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.domain_rounded,
                                color: AppColors.interactive,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  departmentText(scope['name']),
                                  style: const TextStyle(
                                    color: AppColors.brandDeep,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 19,
                                color: AppColors.homeMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_controller.departments.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            searching
                                ? '搜索结果'
                                : scope == null
                                ? '组织架构'
                                : '直属部门',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.brandDeep,
                            ),
                          ),
                          if (_filter.status != null)
                            Text(
                              _filter.status == 1 ? '· 启用' : '· 停用',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.interactive,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_controller.departments.isEmpty)
            SliverToBoxAdapter(
              child: DepartmentEmptyState(
                onAdd: () => showDepartmentEditor(context, _controller),
              ),
            )
          else if (rows.isEmpty)
            const SliverToBoxAdapter(child: DepartmentNoResults())
          else
            departmentRows(
              rows,
              onTap: _open,
              directory: searching ? directory : null,
            ),
          SliverToBoxAdapter(
            child: SizedBox(height: 100 + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }
}
