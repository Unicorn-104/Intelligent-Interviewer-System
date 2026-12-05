import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../theme/app_theme.dart';
import '../data/department_data_source.dart';
import 'department_form_dialog.dart';
import 'department_tree.dart';
import 'department_tree_tile.dart';

Future<void> showDepartmentEditor(
  BuildContext context,
  DepartmentDirectoryController controller, {
  Map<String, dynamic>? department,
  int? parentId,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await showDepartmentSheet<bool>(
    context,
    DepartmentFormSheet(
      departments: controller.departments,
      department: department,
      parentId: parentId,
      onSave: (fields) =>
          controller.save(departmentId(department?['id']), fields),
    ),
  );
}

PreferredSizeWidget departmentAppBar(String title) => AppBar(
  title: Text(title),
  centerTitle: true,
  foregroundColor: AppColors.brandDeep,
  backgroundColor: AppColors.profileBackground,
  surfaceTintColor: Colors.transparent,
  systemOverlayStyle: SystemUiOverlayStyle.dark,
);

Widget departmentRows(
  List<Map<String, dynamic>> rows, {
  required ValueChanged<Map<String, dynamic>> onTap,
  DepartmentDirectory? directory,
  bool separateCards = false,
}) => SliverPadding(
  padding: const EdgeInsets.symmetric(horizontal: 16),
  sliver: SliverList.separated(
    itemCount: rows.length,
    itemBuilder: (context, index) {
      final d = rows[index];
      final path = directory?.path(departmentId(d['id']) ?? 0);
      return ClipRRect(
        borderRadius: separateCards
            ? BorderRadius.circular(18)
            : BorderRadius.vertical(
                top: Radius.circular(index == 0 ? 16 : 0),
                bottom: Radius.circular(index == rows.length - 1 ? 16 : 0),
              ),
        child: DepartmentListTile(
          department: d,
          detailStyle: separateCards,
          onTap: () => onTap(d),
          path: path == null || path.length < 2
              ? null
              : path
                    .take(path.length - 1)
                    .map((d) => departmentText(d['name']))
                    .join(' / '),
        ),
      );
    },
    separatorBuilder: (_, _) => separateCards
        ? const SizedBox(height: 10)
        : const ColoredBox(
            color: AppColors.canvas,
            child: Padding(
              padding: EdgeInsets.only(left: 66),
              child: Divider(
                height: 1,
                thickness: 1,
                color: AppColors.homeBorder,
              ),
            ),
          ),
  ),
);

class DepartmentDirectoryBackground extends StatelessWidget {
  const DepartmentDirectoryBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.profileBackground,
          AppColors.messagesBackground,
          AppColors.profileBackground,
        ],
      ),
    ),
    child: SizedBox.expand(child: child),
  );
}

class DepartmentReloadNotice extends StatelessWidget {
  const DepartmentReloadNotice({super.key, required this.controller});
  final DepartmentDirectoryController controller;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(
          '刷新失败：${controller.error}',
          style: const TextStyle(fontSize: 12, color: AppColors.error),
        ),
        TextButton(
          onPressed: controller.loading ? null : controller.refresh,
          child: const Text('重试'),
        ),
      ],
    ),
  );
}

class DepartmentNoResults extends StatelessWidget {
  const DepartmentNoResults({super.key, this.detail = false});
  final bool detail;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
    child: Column(
      children: [
        Icon(
          detail ? Icons.account_tree_outlined : Icons.search_off_rounded,
          size: 44,
          color: AppColors.homeBlue,
        ),
        const SizedBox(height: 12),
        Text(
          detail ? '暂无下级部门' : '未找到匹配部门',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          detail ? '点击右下角，添加新的子部门' : '试试其他关键词或调整筛选条件',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}
