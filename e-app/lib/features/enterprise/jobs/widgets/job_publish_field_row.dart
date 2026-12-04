import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class JobPublishFieldRow extends StatelessWidget {
  const JobPublishFieldRow({
    super.key,
    required this.label,
    required this.icon,
    required this.child,
    this.multiline = false,
  });
  final String label;
  final IconData icon;
  final Widget child;
  final bool multiline;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 290 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.3;
      final required = label.endsWith('*');
      final caption = Row(
        children: [
          ExcludeSemantics(child: Icon(icon, size: 18, color: AppColors.ink)),
          const SizedBox(width: 8),
          Flexible(
            child: Text.rich(
              TextSpan(
                text: required
                    ? label.substring(0, label.length - 1).trimRight()
                    : label,
                children: [
                  if (required)
                    const TextSpan(
                      text: ' *',
                      style: TextStyle(color: AppColors.error),
                    ),
                ],
              ),
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      );
      final input = Semantics(label: label, child: child);
      if (compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [caption, const SizedBox(height: 7), input],
        );
      }
      return Row(
        crossAxisAlignment: multiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 104,
            child: Padding(
              padding: EdgeInsets.only(top: multiline ? 10 : 0),
              child: caption,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: input),
        ],
      );
    },
  );
}
