import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../theme/app_theme.dart';
import 'department_tree.dart';

enum DepartmentDetailAction { edit, delete }

PreferredSizeWidget departmentDetailAppBar() => AppBar(
  title: const Text(
    '部门详情',
    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
  ),
  centerTitle: false,
  titleSpacing: 4,
  toolbarHeight: 64,
  foregroundColor: AppColors.canvas,
  backgroundColor: Colors.transparent,
  surfaceTintColor: Colors.transparent,
  elevation: 0,
  scrolledUnderElevation: 0,
  systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
    statusBarColor: Colors.transparent,
  ),
  flexibleSpace: const SizedBox.expand(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.departmentHeaderStart,
            AppColors.departmentHeaderEnd,
          ],
        ),
      ),
      child: CustomPaint(painter: _HeaderWaves()),
    ),
  ),
);

class DepartmentDetailBackdrop extends StatelessWidget {
  const DepartmentDetailBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.messagesBackground,
          AppColors.departmentSky,
          AppColors.departmentBackground,
        ],
        stops: [0, .55, 1],
      ),
    ),
    child: CustomPaint(painter: const _AmbientLight(), child: child),
  );
}

class DepartmentDetailBreadcrumbs extends StatelessWidget {
  const DepartmentDetailBreadcrumbs({
    super.key,
    required this.path,
    required this.onHome,
  });
  final List<Map<String, dynamic>> path;
  final VoidCallback onHome;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      IconButton(
        tooltip: '返回组织架构',
        onPressed: onHome,
        icon: const Icon(
          Icons.home_outlined,
          size: 21,
          color: AppColors.textMuted,
        ),
      ),
      for (final (index, node) in path.indexed)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (index > 0) ...[
              const Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: AppColors.brand,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                departmentText(node['name']),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

class DepartmentDetailIdentity extends StatelessWidget {
  const DepartmentDetailIdentity({
    super.key,
    required this.department,
    required this.parentName,
    required this.childCount,
    required this.onAction,
  });
  final Map<String, dynamic> department;
  final String parentName;
  final int childCount;
  final ValueChanged<DepartmentDetailAction> onAction;

  @override
  Widget build(BuildContext context) {
    final enabled = departmentId(department['status']) == 1;
    final id = departmentId(department['id']);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.canvas, AppColors.fieldBackground],
        ),
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: AppColors.canvas),
        boxShadow: [
          BoxShadow(
            color: AppColors.departmentHeaderStart.withValues(alpha: .035),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.profileSky, AppColors.departmentSky],
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.apartment_rounded,
                  color: AppColors.interactive,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 7,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        departmentText(department['name']),
                        style: const TextStyle(
                          fontSize: 21,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: AppColors.departmentInk,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: enabled
                              ? AppColors.homeGreenSoft
                              : AppColors.hairline,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          enabled ? '启用' : '停用',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.2,
                            color: enabled
                                ? AppColors.success
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<DepartmentDetailAction>(
                key: ValueKey('department-more-$id'),
                tooltip: '部门操作',
                onSelected: onAction,
                position: PopupMenuPosition.under,
                offset: const Offset(0, 7),
                color: AppColors.canvas,
                surfaceTintColor: Colors.transparent,
                shadowColor: AppColors.brand.withValues(alpha: .15),
                elevation: 8,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                constraints: const BoxConstraints(minWidth: 148, maxWidth: 240),
                menuPadding: const EdgeInsets.symmetric(vertical: 4),
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Container(
                  width: 34,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.more_horiz_rounded,
                    size: 23,
                    color: AppColors.departmentInk,
                  ),
                ),
                itemBuilder: (_) => [
                  _item(
                    id,
                    DepartmentDetailAction.edit,
                    '编辑部门',
                    Icons.edit_outlined,
                  ),
                  _item(
                    id,
                    DepartmentDetailAction.delete,
                    '删除部门',
                    Icons.delete_outline_rounded,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          _information(
            Icons.person_outline_rounded,
            '负责人：${departmentText(department['leader'], '待指定')}',
          ),
          const SizedBox(height: 12),
          _information(Icons.account_tree_outlined, '上级部门：$parentName'),
          const SizedBox(height: 22),
          _statistics(context),
        ],
      ),
    );
  }

  PopupMenuEntry<DepartmentDetailAction> _item(
    int? id,
    DepartmentDetailAction action,
    String title,
    IconData icon,
  ) => PopupMenuItem<DepartmentDetailAction>(
    key: ValueKey(
      'enterprise-department-${action == DepartmentDetailAction.edit ? 'edit' : 'delete'}-$id',
    ),
    value: action,
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        Icon(
          icon,
          size: 21,
          color: action == DepartmentDetailAction.delete
              ? AppColors.error
              : AppColors.brand,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              color: action == DepartmentDetailAction.delete
                  ? AppColors.error
                  : AppColors.departmentInk,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _information(IconData icon, String label) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 21, color: AppColors.textMuted),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );

  Widget _statistics(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(12) > 17;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, item) in [
            (
              '${departmentId(department['members']) ?? 0}',
              '直属成员',
              Icons.people_outline_rounded,
            ),
            (
              '${departmentId(department['jobs']) ?? 0}',
              '在招岗位',
              Icons.work_outline_rounded,
            ),
            ('$childCount', '子部门', Icons.layers_outlined),
          ].indexed) ...[
            if (index > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.homeBlueSoft, AppColors.departmentStat],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (large) ...[
                      Icon(item.$3, size: 21, color: AppColors.interactive),
                      const SizedBox(height: 7),
                      _number(item.$1),
                    ] else
                      Row(
                        children: [
                          Icon(item.$3, size: 21, color: AppColors.interactive),
                          const SizedBox(width: 7),
                          Expanded(child: _number(item.$1)),
                        ],
                      ),
                    const SizedBox(height: 7),
                    Text(
                      item.$2,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _number(String value) => Text(
    value,
    style: const TextStyle(
      fontSize: 23,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: AppColors.departmentInk,
    ),
  );
}

class DepartmentDetailSectionTitle extends StatelessWidget {
  const DepartmentDetailSectionTitle({super.key});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 3,
        height: 17,
        decoration: BoxDecoration(
          color: AppColors.interactive,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 11),
      const Expanded(
        child: Text(
          '下级部门',
          style: TextStyle(
            fontSize: 18,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: AppColors.departmentInk,
          ),
        ),
      ),
    ],
  );
}

class DepartmentDetailCreateButton extends StatelessWidget {
  const DepartmentDetailCreateButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [AppColors.interactive, AppColors.departmentHeaderStart],
      ),
      borderRadius: BorderRadius.circular(28),
      boxShadow: [
        BoxShadow(
          color: AppColors.interactive.withValues(alpha: .2),
          blurRadius: 18,
          offset: const Offset(0, 7),
        ),
      ],
    ),
    child: FloatingActionButton.extended(
      key: const Key('department-add-child'),
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.canvas,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const StadiumBorder(),
      onPressed: onPressed,
      icon: const Icon(Icons.add_rounded, size: 24),
      label: const Text('新增子部门', style: TextStyle(fontSize: 15)),
    ),
  );
}

class _HeaderWaves extends CustomPainter {
  const _HeaderWaves();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.canvas.withValues(alpha: .045);
    for (final offset in [.0, .2]) {
      final wave = Path()
        ..moveTo(size.width * (.48 + offset), size.height)
        ..quadraticBezierTo(
          size.width * (.82 + offset),
          size.height * .25,
          size.width * (1.1 + offset),
          size.height * .65,
        )
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(wave, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HeaderWaves oldDelegate) => false;
}

class _AmbientLight extends CustomPainter {
  const _AmbientLight();
  @override
  void paint(Canvas canvas, Size size) {
    final glow = Rect.fromCircle(
      center: Offset(size.width * .08, size.height * .38),
      radius: size.width * .95,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.canvas.withValues(alpha: .5),
            AppColors.canvas.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    final lower = Rect.fromCircle(
      center: Offset(size.width, size.height * .82),
      radius: size.width,
    );
    canvas.drawOval(
      lower,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.canvas.withValues(alpha: .35),
            AppColors.canvas.withValues(alpha: 0),
          ],
        ).createShader(lower),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientLight oldDelegate) => false;
}
