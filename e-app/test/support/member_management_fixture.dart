import 'dart:async';

import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/profile/data/member_management_data_source.dart';

List<Map<String, dynamic>> memberFixtures() => [
  {
    'userId': 1,
    'nickName': '合成招聘经理',
    'userName': 'synthetic.admin',
    'dept': '人力资源部',
    'jobTitle': '招聘经理',
    'roleId': 101,
    'enabled': true,
  },
  {
    'userId': 2,
    'nickName': '张明远',
    'userName': 'synthetic.hr.a',
    'dept': '人力资源部',
    'jobTitle': '招聘顾问',
    'roleId': 102,
    'enabled': '1',
  },
  {
    'userId': 3,
    'nickName': '李文轩',
    'userName': 'synthetic.product',
    'dept': '产品研发部',
    'jobTitle': '产品经理',
    'roleId': 103,
    'enabled': 1,
  },
  {
    'userId': 4,
    'nickName': '王浩然',
    'userName': 'synthetic.engineer',
    'dept': '前端研发组',
    'jobTitle': '前端工程师',
    'roleId': 103,
    'enabled': 1,
  },
  {
    'userId': 5,
    'nickName': '陈雨桐',
    'userName': 'synthetic.hr.b',
    'dept': '人力资源部',
    'jobTitle': '招聘专员',
    'roleId': 102,
    'enabled': 0,
  },
  {
    'userId': 6,
    'nickName': '刘思远',
    'userName': 'synthetic.other',
    'dept': '',
    'jobTitle': '',
    'roleId': 999,
    'enabled': false,
  },
];

class FakeMemberSource extends MemberManagementDataSource {
  List<MemberRole> customRoles = [];
  final edits = <MemberRoleEdit>[];
  bool catalogFails = false;
  bool canManage = true;
  int nextRoleId = 1000;
  @override
  Future<MemberRoleCatalog> loadRoles() async {
    if (catalogFails) throw const ApiException('角色加载失败');
    return MemberRoleCatalog([
      for (final entry in memberRoles.entries)
        MemberRole(entry.key, entry.value),
      ...customRoles,
    ], canManage: canManage);
  }

  @override
  Future<Map<String, dynamic>> saveRoles(int id, MemberRoleEdit edit) async {
    edits.add(edit);
    // changeRole owns the failure/gate in the existing regression fixture.
    await changeRole(id, edit.roleId);
    customRoles.removeWhere((role) => edit.deleteRoleIds.contains(role.id));
    final ids = <int, int>{};
    for (final role in edit.createRoles) {
      final saved = MemberRole(nextRoleId++, role.name, custom: true);
      customRoles.add(saved);
      ids[role.id] = saved.id;
    }
    final selected = ids[edit.roleId] ?? edit.roleId;
    final name = (await loadRoles()).names[selected]!;
    rows = rows
        .map(
          (member) => member['userId'] == id
              ? {...member, 'roleId': selected, 'roleName': name}
              : member,
        )
        .toList();
    return {'roleId': selected, 'roleName': name};
  }

  List<Map<String, dynamic>> rows = memberFixtures();
  int loads = 0;
  bool loadFails = false,
      roleFails = false,
      statusFails = false,
      inviteFails = false;
  Completer<void>? roleGate, statusGate, inviteGate;
  final loadGates = <Completer<List<Map<String, dynamic>>>>[];
  final roles = <(int, int)>[],
      statuses = <(int, bool)>[],
      invites = <Map<String, Object?>>[];
  @override
  Future<List<Map<String, dynamic>>> load() async {
    loads++;
    if (loadGates.isNotEmpty) return loadGates.removeAt(0).future;
    if (loadFails) throw const ApiException('示例成员加载失败');
    return rows.map((member) => Map<String, dynamic>.from(member)).toList();
  }

  @override
  Future<void> changeRole(int id, int role) async {
    roles.add((id, role));
    await roleGate?.future;
    if (roleFails) throw const ApiException('角色保存失败');
    rows = rows
        .map(
          (member) =>
              member['userId'] == id ? {...member, 'roleId': role} : member,
        )
        .toList();
  }

  @override
  Future<void> changeStatus(int id, bool enabled) async {
    statuses.add((id, enabled));
    await statusGate?.future;
    if (statusFails) throw const ApiException('状态保存失败');
    rows = rows
        .map(
          (member) =>
              member['userId'] == id ? {...member, 'enabled': enabled} : member,
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>> invite(Map<String, Object?> fields) async {
    invites.add(Map.from(fields));
    await inviteGate?.future;
    if (inviteFails) throw const ApiException('账号已存在');
    rows.add({
      ...fields,
      'userId': 20 + invites.length,
      'jobTitle': '',
      'enabled': 1,
    });
    return {
      'userId': 20 + invites.length,
      'initPassword': 'synthetic-only-password',
    };
  }
}
