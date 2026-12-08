import 'package:flutter/foundation.dart';
import 'package:lpinyin/lpinyin.dart';

import '../../../../api/enterprise_management_api.dart';
import '../../../../api/message_api.dart' as im;
import '../../../../core/network/api_exception.dart';
import 'profile_data_source.dart';

const memberRoles = <int, String>{101: '管理员', 102: 'HR', 103: '面试官'};
typedef MemberFilters = ({int? roleId, String? department});
const allMemberFilters = (roleId: null, department: null);

int? memberId(Object? value) => int.tryParse('$value');
bool memberEnabled(Map<String, dynamic> member) =>
    member['enabled'] == true || memberId(member['enabled']) == 1;
String memberText(Object? value, [String fallback = '未填写']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

String memberDisplayName(Map<String, dynamic> member) =>
    memberText(member['nickName'], memberText(member['userName'], '未命名成员'));

/// 招聘团队右侧字母索引，顺序与微信通讯录一致。
const memberIndexLetters = [
  'A',
  'B',
  'C',
  'D',
  'E',
  'F',
  'G',
  'H',
  'I',
  'J',
  'K',
  'L',
  'M',
  'N',
  'O',
  'P',
  'Q',
  'R',
  'S',
  'T',
  'U',
  'V',
  'W',
  'X',
  'Y',
  'Z',
  '#',
];

String memberInitial(String name) {
  final text = name.trim();
  if (text.isEmpty) return '#';
  final ascii = RegExp(r'^[A-Za-z]').firstMatch(text);
  if (ascii != null) return ascii.group(0)!.toUpperCase();
  try {
    final short = PinyinHelper.getShortPinyin(text);
    final pinyin = RegExp(r'^[A-Za-z]').firstMatch(short);
    if (pinyin != null) return pinyin.group(0)!.toUpperCase();
  } catch (_) {
    // 非中文或词典缺失时归入 #，不影响成员展示。
  }
  return '#';
}

String _memberSortKey(String name) {
  try {
    final pinyin = PinyinHelper.getShortPinyin(name.trim()).toLowerCase();
    if (pinyin.isNotEmpty) return pinyin;
  } catch (_) {
    // 保留原始名称作为排序键。
  }
  return name.trim().toLowerCase();
}

class MemberSection {
  const MemberSection(this.letter, this.members);
  final String letter;
  final List<Map<String, dynamic>> members;
}

List<MemberSection> groupMembersByInitial(List<Map<String, dynamic>> members) {
  final groups = <String, List<Map<String, dynamic>>>{};
  for (final member in members) {
    final name = memberDisplayName(member);
    groups.putIfAbsent(memberInitial(name), () => []).add(member);
  }
  final letters = groups.keys.toList()
    ..sort((a, b) {
      if (a == '#') return 1;
      if (b == '#') return -1;
      return a.compareTo(b);
    });
  return [
    for (final letter in letters)
      MemberSection(
        letter,
        groups[letter]!..sort((a, b) {
          final byName = _memberSortKey(memberDisplayName(a))
              .compareTo(_memberSortKey(memberDisplayName(b)));
          if (byName != 0) return byName;
          return (memberId(a['userId']) ?? 0).compareTo(
            memberId(b['userId']) ?? 0,
          );
        }),
      ),
  ];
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

typedef MemberIdentity = ({int? id, String avatar});

/// 成员接口之外的头像补充来源。
///
/// 兼容尚未返回头像字段的旧后端：本人头像取个人资料，已有会话的同事
/// 头像取会话对端信息；均失败时仍保留姓名首字回退。
class MemberAvatarHints {
  const MemberAvatarHints({
    this.currentUserId,
    this.currentAvatar = '',
    this.peers = const {},
  });
  final int? currentUserId;
  final String currentAvatar;
  final Map<int, String> peers;

  String avatarFor(int? userId) {
    if (userId == null) return '';
    if (userId == currentUserId) return currentAvatar;
    return peers[userId] ?? '';
  }
}

List<Map<String, dynamic>> withMemberAvatars(
  List<Map<String, dynamic>> members,
  MemberAvatarHints hints,
) => members.map((member) {
  final result = Map<String, dynamic>.from(member);
  if (memberText(result['avatar'], '').isEmpty) {
    final avatar = hints.avatarFor(memberId(result['userId']));
    if (avatar.isNotEmpty) result['avatar'] = avatar;
  }
  return result;
}).toList();

class MemberManagementDataSource {
  const MemberManagementDataSource();
  Future<List<Map<String, dynamic>>> load() => loadEnterpriseMembers();

  Future<MemberAvatarHints> loadAvatarHints() async {
    final identityFuture = const ProfileDataSource()
        .loadProfile()
        .then<MemberIdentity>(
          (profile) => (id: profile.id, avatar: profile.avatar),
          onError: (Object _) => (id: null, avatar: ''),
        );
    final peersFuture = im.listImSessions().then<Map<int, String>>((rows) {
      final avatars = <int, String>{};
      for (final row in rows) {
        final id = memberId(row['peerId']);
        final avatar = memberText(row['peerAvatar'], '');
        if (id != null && avatar.isNotEmpty) avatars[id] = avatar;
      }
      return avatars;
    }, onError: (Object _) => const <int, String>{});
    final identity = await identityFuture;
    final peers = await peersFuture;
    return MemberAvatarHints(
      currentUserId: identity.id,
      currentAvatar: identity.avatar,
      peers: peers,
    );
  }
}

class MemberManagementController extends ChangeNotifier {
  MemberManagementController(this.source);
  final MemberManagementDataSource source;
  List<Map<String, dynamic>> members = const [];
  int? currentUserId;
  bool loaded = false;
  String? error;
  int _request = 0;
  bool _disposed = false;

  Future<void> refresh() async {
    final request = ++_request;
    final hints = source.loadAvatarHints().then<MemberAvatarHints>(
      (value) => value,
      onError: (Object _) => const MemberAvatarHints(),
    );
    try {
      final result = await source.load();
      final avatarHints = await hints;
      if (_disposed || request != _request) return;
      members = withMemberAvatars(result, avatarHints);
      currentUserId = avatarHints.currentUserId;
      loaded = true;
      error = null;
    } catch (failure) {
      if (!_disposed && request == _request) error = memberFailure(failure);
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
