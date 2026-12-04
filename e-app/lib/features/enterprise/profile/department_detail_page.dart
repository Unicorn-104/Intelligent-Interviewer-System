import 'package:flutter/material.dart';

import '../../../widgets/page_states.dart';
import 'data/department_data_source.dart';
import 'widgets/department_tree.dart';
import 'widgets/department_form_dialog.dart';
import 'widgets/department_sheets.dart';
import 'widgets/department_directory_layout.dart';
import 'widgets/department_detail_visuals.dart';

class DepartmentDetailPage extends StatelessWidget {
  const DepartmentDetailPage({
    super.key,
    required this.id,
    required this.controller,
    required this.rootRoute,
  });
  final int id;
  final DepartmentDirectoryController controller;
  final Route<dynamic> rootRoute;

  void _open(BuildContext context, Map<String, dynamic> department) {
    final childId = departmentId(department['id']);
    if (childId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DepartmentDetailPage(
          id: childId,
          controller: controller,
          rootRoute: rootRoute,
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    DepartmentDetailAction action,
    Map<String, dynamic> department,
    List<Map<String, dynamic>> children,
  ) async {
    if (action == DepartmentDetailAction.edit) {
      await showDepartmentEditor(context, controller, department: department);
      return;
    }
    final deleted = await showDepartmentSheet<bool>(
      context,
      DepartmentDeleteSheet(
        department: department,
        hasChildren: children.isNotEmpty,
        onDelete: () => controller.delete(id),
      ),
    );
    if (deleted == true && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final directory = DepartmentDirectory(controller.departments);
      final department = directory.find(id);
      final children = directory.children(id);
      final parentName = departmentId(department?['parentId']) == 0
          ? '无（一级部门）'
          : departmentText(
              directory.find(
                departmentId(department?['parentId']) ?? 0,
              )?['name'],
              '未提供',
            );
      return DepartmentDetailBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: departmentDetailAppBar(),
          floatingActionButton: department == null
              ? null
              : DepartmentDetailCreateButton(
                  onPressed: () =>
                      showDepartmentEditor(context, controller, parentId: id),
                ),
          body: department == null
              ? PageMessage(
                  icon: Icons.account_tree_outlined,
                  title: '该部门已不存在',
                  message: '返回上一层查看最新组织架构',
                  onAction: () => Navigator.pop(context),
                )
              : RefreshIndicator(
                  onRefresh: controller.refresh,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              DepartmentDetailBreadcrumbs(
                                path: directory.path(id),
                                onHome: () => Navigator.popUntil(
                                  context,
                                  (route) => identical(route, rootRoute),
                                ),
                              ),
                              const SizedBox(height: 12),
                              DepartmentDetailIdentity(
                                department: department,
                                parentName: parentName,
                                childCount: children.length,
                                onAction: (action) => _onAction(
                                  context,
                                  action,
                                  department,
                                  children,
                                ),
                              ),
                              if (controller.error != null)
                                DepartmentReloadNotice(controller: controller),
                              const SizedBox(height: 24),
                              const DepartmentDetailSectionTitle(),
                            ],
                          ),
                        ),
                      ),
                      if (children.isEmpty)
                        const SliverToBoxAdapter(
                          child: DepartmentNoResults(detail: true),
                        )
                      else
                        departmentRows(
                          children,
                          onTap: (department) => _open(context, department),
                          separateCards: true,
                        ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 110 + MediaQuery.paddingOf(context).bottom,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      );
    },
  );
}
