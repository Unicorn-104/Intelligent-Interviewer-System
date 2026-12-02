class ExamInvitation {
  const ExamInvitation({
    required this.title,
    required this.description,
    required this.url,
  });

  final String title;
  final String description;
  final Uri url;
  int get scheduleId => int.parse(url.queryParameters['scheduleId']!);

  static ExamInvitation? parse(String content) {
    final header = RegExp(r'^【笔试邀请(?:[·・]([^】]+))?】').firstMatch(content);
    if (header == null) return null;
    for (final match in RegExp(
      r'''(?:https?://[^\s<>"【】]+|(?<![\w/])/(?:user/|agent/)?exam\?[^\s<>"【】]+)''',
    ).allMatches(content)) {
      final raw = match.group(0)!.replaceFirst(RegExp(r'[。，；、)）]+$'), '');
      final url = Uri.tryParse(raw);
      if (url == null ||
          url.userInfo.isNotEmpty ||
          url.hasFragment ||
          (url.hasScheme &&
              (!['http', 'https'].contains(url.scheme) || url.host.isEmpty)) ||
          (!url.hasScheme && url.hasAuthority) ||
          !['/exam', '/user/exam', '/agent/exam'].contains(url.path)) {
        continue;
      }
      final ids = url.queryParametersAll['scheduleId'];
      if (ids == null ||
          ids.length != 1 ||
          !RegExp(r'^[1-9][0-9]{0,17}$').hasMatch(ids.single)) {
        continue;
      }
      final description = content
          .substring(header.end, match.start)
          .replaceFirst(RegExp(r'请(?:点击链接进入|在截止前进入笔试作答)[：:]?\s*$'), '')
          .trim()
          .replaceFirst(RegExp(r'[。；，,]+$'), '');
      return ExamInvitation(
        title: header.group(1)?.trim() ?? '在线笔试',
        description: description.isEmpty ? '请查看笔试安排' : description,
        url: url,
      );
    }
    return null;
  }
}
