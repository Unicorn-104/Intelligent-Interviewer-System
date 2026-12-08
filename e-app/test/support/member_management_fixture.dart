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
  int? selfId = 1;
  String selfAvatar = '';
  Map<int, String> peerAvatars = const {};

  @override
  Future<MemberAvatarHints> loadAvatarHints() async => MemberAvatarHints(
    currentUserId: selfId,
    currentAvatar: selfAvatar,
    peers: peerAvatars,
  );

  List<Map<String, dynamic>> rows = memberFixtures();
  int loads = 0;
  bool loadFails = false;
  final loadGates = <Completer<List<Map<String, dynamic>>>>[];

  @override
  Future<List<Map<String, dynamic>>> load() async {
    loads++;
    if (loadGates.isNotEmpty) return loadGates.removeAt(0).future;
    if (loadFails) throw const ApiException('示例招聘团队加载失败');
    return rows.map((member) => Map<String, dynamic>.from(member)).toList();
  }
}
