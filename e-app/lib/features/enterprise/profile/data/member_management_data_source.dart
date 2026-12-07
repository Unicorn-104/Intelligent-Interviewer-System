import 'package:flutter/foundation.dart';

import '../../../../api/enterprise_management_api.dart';
import '../../../../core/network/api_exception.dart';
import 'member_role_models.dart';
export 'member_role_models.dart';

const memberRoles = <int, String>{101: '管理员', 102: 'HR', 103: '面试官'};
typedef MemberFilters = ({int? roleId, String? department, bool? enabled});
const allMemberFilters = (roleId: null, department: null, enabled: null);

int? memberId(Object? value) => int.tryParse('$value');
bool memberEnabled(Map<String, dynamic> member) =>
    member['enabled'] == true || memberId(member['enabled']) == 1;
String memberText(Object? value, [String fallback = '未填写']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

String memberDepartment(Map<String, dynamic> member) =>
    memberText(member['dept'], '未分配');
String memberFailure(Object error) =>
    error is ApiException ? error.message : '请求失败，请稍后重试';

List<Map<String, dynamic>> filterMembers(
  List<Map<String, dynamic>> members,
  String query,
  MemberFilters filters,
) {
  final keyword = query.trim().toLowerCase();
  return members
      .where(
        (member) =>
            (filters.roleId == null ||
                memberId(member['roleId']) == filters.roleId) &&
            (filters.department == null ||
                memberDepartment(member) == filters.department) &&
            (filters.enabled == null ||
                memberEnabled(member) == filters.enabled) &&
            (keyword.isEmpty ||
                ['nickName', 'userName'].any(
                  (field) => memberText(
                    member[field],
                    '',
                  ).toLowerCase().contains(keyword),
                )),
      )
      .toList();
}

class MemberManagementDataSource {
  const MemberManagementDataSource();
  Future<List<Map<String, dynamic>>> load() => loadEnterpriseMembers();
  Future<void> changeRole(int id, int roleId) => updateMemberRole(id, roleId);
  Future<MemberRoleCatalog> loadRoles() async =>
      MemberRoleCatalog.fromJson(await loadMemberRoles());
  Future<Map<String, dynamic>> saveRoles(int id, MemberRoleEdit edit) =>
      saveMemberRoles(id, edit.toJson());
  Future<void> changeStatus(int id, bool enabled) =>
      updateMemberStatus(id, enabled);
  Future<Map<String, dynamic>> invite(Map<String, Object?> fields) =>
      inviteEnterpriseMember(fields);
}

class MemberManagementController extends ChangeNotifier {
  MemberManagementController(this.source);
  final MemberManagementDataSource source;
  List<Map<String, dynamic>> members = const [];
  MemberRoleCatalog? catalog;
  Map<int, String> get roleNames => {
    ...memberRoles,
    for (final member in members)
      if (memberId(member['roleId']) != null && member['roleName'] != null)
        memberId(member['roleId'])!: '${member['roleName']}',
    ...?catalog?.names,
  };
  final busyIds = <int>{};
  bool loaded = false;
  String? error;
  int _request = 0;
  bool _disposed = false;

  Future<void> refresh() async {
    final request = ++_request;
    // Catalog errors must not hide an otherwise readable member list.
    final roles = source.loadRoles().then<MemberRoleCatalog?>(
      (value) => value,
      onError: (Object _) => null,
    );
    try {
      final result = await source.load();
      final nextCatalog = await roles;
      if (_disposed || request != _request) return;
      catalog = nextCatalog;
      members = result
          .map((member) => Map<String, dynamic>.from(member))
          .toList();
      loaded = true;
      error = null;
    } catch (failure) {
      if (!_disposed && request == _request) error = memberFailure(failure);
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> changeRole(int id, int roleId) =>
      _update(id, () => source.changeRole(id, roleId), {'roleId': roleId});
  Future<bool> saveRoles(int id, MemberRoleEdit edit) async {
    Map<String, dynamic>? result;
    return _update(
      id,
      () async {
        result = await source.saveRoles(id, edit);
        if (!_disposed) catalog = null;
      },
      {},
      resultFields: () => {
        'roleId': result!['roleId'],
        'roleName': result!['roleName'],
      },
    );
  }

  Future<bool> changeStatus(int id, bool enabled) =>
      _update(id, () => source.changeStatus(id, enabled), {'enabled': enabled});

  Future<bool> _update(
    int id,
    Future<void> Function() write,
    Map<String, Object?> fields, {
    Map<String, Object?> Function()? resultFields,
  }) async {
    if (!busyIds.add(id)) return false;
    ++_request; // Invalidate reads started before this mutation.
    notifyListeners();
    try {
      await write();
      if (_disposed) return true;
      ++_request;
      members = members
          .map(
            (member) => memberId(member['userId']) == id
                ? {...member, ...fields, ...?resultFields?.call()}
                : member,
          )
          .toList();
      notifyListeners();
      await refresh(); // Reload failure is presented separately from a successful write.
      return true;
    } finally {
      if (!_disposed) {
        busyIds.remove(id);
        notifyListeners();
      }
    }
  }

  Future<Map<String, dynamic>> invite(Map<String, Object?> fields) async {
    final result = await source.invite(fields);
    if (!_disposed) await refresh();
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
