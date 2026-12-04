class MemberRole {
  const MemberRole(
    this.id,
    this.name, {
    this.custom = false,
    this.memberCount = 0,
  });
  final int id;
  final String name;
  final bool custom;
  final int memberCount;
  factory MemberRole.fromJson(Map<String, dynamic> json) => MemberRole(
    int.parse('${json['id']}'),
    '${json['name']}',
    custom: json['custom'] == true,
    memberCount: int.tryParse('${json['memberCount']}') ?? 0,
  );
}

class MemberRoleCatalog {
  const MemberRoleCatalog(this.roles, {required this.canManage});
  final List<MemberRole> roles;
  final bool canManage;
  factory MemberRoleCatalog.fromJson(Map<String, dynamic> json) =>
      MemberRoleCatalog(
        (json['roles'] as List)
            .map(
              (r) => MemberRole.fromJson(Map<String, dynamic>.from(r as Map)),
            )
            .toList(),
        canManage: json['canManage'] == true,
      );
  Map<int, String> get names => {for (final role in roles) role.id: role.name};
}

class MemberRoleEdit {
  const MemberRoleEdit({
    required this.roleId,
    this.createRoles = const [],
    this.deleteRoleIds = const [],
  });
  final int roleId;
  final List<MemberRole> createRoles;
  final List<int> deleteRoleIds;
  Map<String, Object?> toJson() => {
    'roleId': roleId,
    'createRoles': [
      for (final role in createRoles) {'tempId': role.id, 'name': role.name},
    ],
    'deleteRoleIds': deleteRoleIds,
  };
}
