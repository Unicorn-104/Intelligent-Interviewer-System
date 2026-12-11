import 'package:flutter/material.dart';

class AuthAgreementRow extends StatelessWidget {
  const AuthAgreementRow({
    super.key,
    required this.agreed,
    required this.onChanged,
    required this.onOpen,
  });

  final bool agreed;
  final ValueChanged<bool>? onChanged;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 32,
          height: 40,
          child: Checkbox(
            side: const BorderSide(color: Color(0xFF112952), width: 1.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(3),
            ),
            value: agreed,
            onChanged: onChanged == null
                ? null
                : (value) => onChanged?.call(value ?? false),
          ),
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('我已阅读并同意', style: Theme.of(context).textTheme.bodySmall),
              TextButton(
                onPressed: () => onOpen('用户协议'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('《用户协议》'),
              ),
              Text('和', style: Theme.of(context).textTheme.bodySmall),
              TextButton(
                onPressed: () => onOpen('隐私政策'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('《隐私政策》'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

void showAuthPolicy(BuildContext context, String title) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text('协议正文将在内容审核完成后接入。当前登录仅用于本地开发和接口联调。'),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('我知道了'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
