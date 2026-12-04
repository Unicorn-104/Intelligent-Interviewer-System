import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

int? departmentId(Object? value) => int.tryParse('$value');
String departmentText(Object? value, [String fallback = '未命名部门']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

/// A stable, cycle-safe projection of the API's flat department list.
class DepartmentBranch {
  const DepartmentBranch(this.data, this.rails, this.last, this.hasChildren);
  final Map<String, dynamic> data;
  final List<bool> rails;
  final bool last;
  final bool hasChildren;
  int get depth => rails.length;
  int? get id => departmentId(data['id']);
}

List<DepartmentBranch> departmentBranches(
  List<Map<String, dynamic>> departments, {
  Set<int> collapsed = const {},
}) {
  final children = <int, List<Map<String, dynamic>>>{};
  final ids = departments.map((d) => departmentId(d['id'])).toSet();
  final roots = <Map<String, dynamic>>[];
  for (final d in departments) {
    final parent = departmentId(d['parentId']) ?? 0;
    if (parent == 0 || !ids.contains(parent)) {
      roots.add(d);
    } else {
      children.putIfAbsent(parent, () => []).add(d);
    }
  }
  void sort(List<Map<String, dynamic>> list) => list.sort((a, b) {
    final order = (departmentId(a['orderNum']) ?? 0).compareTo(
      departmentId(b['orderNum']) ?? 0,
    );
    return order != 0
        ? order
        : (departmentId(a['id']) ?? 0).compareTo(departmentId(b['id']) ?? 0);
  });
  sort(roots);
  for (final list in children.values) {
    sort(list);
  }
  final visited = <Map<String, dynamic>>{};
  final rows = <DepartmentBranch>[];
  void walk(List<Map<String, dynamic>> list, List<bool> rails, bool visible) {
    for (var i = 0; i < list.length; i++) {
      final d = list[i];
      if (!visited.add(d)) continue;
      final id = departmentId(d['id']);
      final nested = children[id] ?? const <Map<String, dynamic>>[];
      final last = i == list.length - 1;
      if (visible) {
        rows.add(
          DepartmentBranch(
            d,
            rails,
            last,
            nested.any((v) => !visited.contains(v)),
          ),
        );
      }
      // Visit hidden descendants too, so a collapsed branch cannot reappear as a root.
      walk(nested, [...rails, !last], visible && !collapsed.contains(id));
    }
  }

  walk(roots, [], true);
  for (final d in departments) {
    if (!visited.contains(d)) walk([d], [], true);
  }
  return rows;
}

class DepartmentDirectory {
  DepartmentDirectory(this.departments);
  final List<Map<String, dynamic>> departments;

  Map<String, dynamic>? find(int id) =>
      departments.where((d) => departmentId(d['id']) == id).firstOrNull;
  List<Map<String, dynamic>> get roots =>
      departmentBranches(departments)
          .where((row) => row.depth == 0)
          .map((row) => row.data)
          .toList();

  List<Map<String, dynamic>> path(int id) {
    final result = <Map<String, dynamic>>[];
    final visited = <int>{};
    Map<String, dynamic>? node = find(id);
    while (node != null) {
      final nodeId = departmentId(node['id']);
      if (nodeId == null || !visited.add(nodeId)) break;
      result.insert(0, node);
      final parent = departmentId(node['parentId']);
      node = parent == null || parent == 0 ? null : find(parent);
    }
    return result;
  }

  List<Map<String, dynamic>> children(int id) {
    final ancestors = path(id).map((d) => departmentId(d['id'])).toSet();
    return _sorted(
      departments.where(
        (d) =>
            departmentId(d['parentId']) == id &&
            !ancestors.contains(departmentId(d['id'])),
      ),
    );
  }

  List<Map<String, dynamic>> search(
    String query, {
    String field = 'all',
    int? status,
  }) {
    final keyword = query.trim().toLowerCase();
    final fields = field == 'all' ? ['name', 'leader'] : [field];
    return _sorted(
      departments.where(
        (d) =>
            (status == null || departmentId(d['status']) == status) &&
            (keyword.isEmpty ||
                fields.any(
                  (key) => departmentText(
                    d[key],
                    '',
                  ).toLowerCase().contains(keyword),
                )),
      ),
    );
  }

  List<Map<String, dynamic>> _sorted(Iterable<Map<String, dynamic>> rows) =>
      rows.toList()..sort((a, b) {
        final result = (departmentId(a['orderNum']) ?? 0).compareTo(
          departmentId(b['orderNum']) ?? 0,
        );
        return result != 0
            ? result
            : (departmentId(a['id']) ?? 0).compareTo(
                departmentId(b['id']) ?? 0,
              );
      });
}

/// Three compact values share a single strip instead of three tall cards.
class DepartmentOverview extends StatelessWidget {
  const DepartmentOverview({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 13),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: AppColors.messagesDivider),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in [
          ('deptCount', '部门总数'),
          ('memberCount', '在职成员'),
          ('positionCount', '在招岗位'),
        ])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                children: [
                  Text(
                    '${departmentId(data[item.$1]) ?? 0}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      height: 1.15,
                      color: AppColors.brandDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.$2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class DepartmentEmptyState extends StatelessWidget {
  const DepartmentEmptyState({super.key, required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
    child: Column(
      children: [
        const SizedBox(
          width: 144,
          height: 124,
          child: CustomPaint(painter: _FolderPainter()),
        ),
        const SizedBox(height: 20),
        const Text(
          '暂无部门数据',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            color: AppColors.brandDeep,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '创建第一个部门，搭建企业组织架构',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('department-empty-add'),
          onPressed: onAdd,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('新增部门'),
        ),
      ],
    ),
  );
}

class _FolderPainter extends CustomPainter {
  const _FolderPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 144, size.height / 124);
    canvas.drawCircle(
      const Offset(72, 61),
      55,
      Paint()..color = AppColors.primarySoft,
    );
    final folder = RRect.fromRectAndRadius(
      const Rect.fromLTWH(25, 36, 94, 72),
      const Radius.circular(9),
    );
    canvas.drawRRect(folder, Paint()..color = AppColors.homeBlue);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(38, 21, 68, 72),
        const Radius.circular(6),
      ),
      Paint()..color = AppColors.publishBorder,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(33, 30, 78, 64),
        const Radius.circular(6),
      ),
      Paint()..color = AppColors.canvas,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(44, 41.0 + i * 10, 52, 4),
          const Radius.circular(2),
        ),
        Paint()..color = AppColors.profileCardWave,
      );
    }
    final front = Path()
      ..moveTo(25, 57)
      ..lineTo(54, 57)
      ..lineTo(63, 67)
      ..lineTo(119, 67)
      ..quadraticBezierTo(126, 67, 124, 75)
      ..lineTo(117, 111)
      ..lineTo(30, 111)
      ..lineTo(21, 65)
      ..quadraticBezierTo(20, 57, 25, 57);
    canvas.drawPath(
      front,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.profileSky, AppColors.homeBlue],
        ).createShader(const Rect.fromLTWH(20, 57, 106, 55)),
    );
  }

  @override
  bool shouldRepaint(covariant _FolderPainter oldDelegate) => false;
}
