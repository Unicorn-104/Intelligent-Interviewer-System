final _emailPattern = RegExp(
  r'^[a-z0-9_+%-]+(?:\.[a-z0-9_+%-]+)*@(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$',
);

String? validateAuthEmail(String value) {
  final address = value.trim().toLowerCase();
  if (address.isEmpty) return '请输入邮箱地址';
  if (address.length > 50 || !_emailPattern.hasMatch(address)) {
    return '请输入不超过 50 个字符的有效邮箱';
  }
  return null;
}
