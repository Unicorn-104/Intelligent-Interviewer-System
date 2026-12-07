import 'dart:async';

import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/department_data_source.dart';

List<Map<String, dynamic>> departments() => [
  {
    'id': 1,
    'parentId': 0,
    'name': '示例科技（总部）',
    'leader': '总部负责人',
    'status': 1,
    'members': 12,
    'jobs': 0,
  },
  {
    'id': 2,
    'parentId': 1,
    'name': '产品研发部',
    'leader': '研发负责人',
    'status': 1,
    'members': 18,
    'jobs': 4,
  },
  {
    'id': 3,
    'parentId': 2,
    'name': '前端研发组',
    'leader': '前端负责人',
    'status': 1,
    'members': 0,
    'jobs': 2,
  },
  {
    'id': 4,
    'parentId': 2,
    'name': '后端研发组',
    'leader': '后端负责人',
    'status': 1,
    'members': 7,
    'jobs': 2,
  },
  {
    'id': 5,
    'parentId': 1,
    'name': '设计中心',
    'leader': '设计负责人',
    'status': 0,
    'members': 4,
    'jobs': 1,
  },
];

class FakeDepartmentSource extends DepartmentDataSource {
  List<Map<String, dynamic>> rows = departments();
  int loads = 0;
  bool loadFails = false, saveFails = false, deleteFails = false;
  Completer<void>? saveGate, deleteGate;
  final created = <Map<String, Object?>>[];
  final updated = <(int, Map<String, Object?>)>[];
  final deleted = <int>[];
  @override
  Future<Map<String, dynamic>> load() async {
    loads++;
    if (loadFails) throw const ApiException('示例网络错误');
    return {
      'deptCount': rows.length,
      'memberCount': 42,
      'positionCount': 6,
      'depts': rows.map((d) => Map<String, dynamic>.from(d)).toList(),
    };
  }

  @override
  Future<void> create(Map<String, Object?> fields) async {
    created.add(Map.from(fields));
    await saveGate?.future;
    if (saveFails) throw const ApiException('示例保存失败');
    rows.add({
      ...fields,
      'id': 20 + created.length,
      'status': 1,
      'members': 0,
      'jobs': 0,
    });
  }

  @override
  Future<void> update(int id, Map<String, Object?> fields) async {
    updated.add((id, Map.from(fields)));
    await saveGate?.future;
    if (saveFails) throw const ApiException('示例保存失败');
    rows = rows.map((d) => d['id'] == id ? {...d, ...fields} : d).toList();
  }

  @override
  Future<void> delete(int id) async {
    deleted.add(id);
    await deleteGate?.future;
    if (deleteFails) throw const ApiException('服务端发现部门仍有成员');
    rows.removeWhere((d) => d['id'] == id);
  }
}
