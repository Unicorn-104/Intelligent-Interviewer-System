import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class MessageCenterBackdrop extends StatelessWidget {
  const MessageCenterBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.messagesBackground,
          AppColors.messagesSky,
          AppColors.messagesBackground,
        ],
        stops: [0, .58, 1],
      ),
    ),
    child: CustomPaint(painter: const _MessageWaves(), child: child),
  );
}

class _MessageWaves extends CustomPainter {
  const _MessageWaves();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final glow = Rect.fromLTWH(-w * .35, -h * .18, w * 1.5, h * .65);
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.canvas.withValues(alpha: .72),
            AppColors.canvas.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    final top = Path()
      ..moveTo(0, h * .15)
      ..cubicTo(w * .42, h * .21, w * .61, h * .045, w, h * .055);
    canvas.drawPath(
      top,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.canvas.withValues(alpha: .5),
    );
    final back = Path()
      ..moveTo(0, h * .84)
      ..cubicTo(w * .54, h * .87, w * .66, h * .64, w, h * .69)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      back,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            AppColors.messagesWave.withValues(alpha: .66),
            AppColors.messagesBackground.withValues(alpha: .15),
          ],
        ).createShader(Offset.zero & size),
    );
    final front = Path()
      ..moveTo(0, h * .76)
      ..cubicTo(w * .38, h * .70, w * .68, h * .91, w, h * .88)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()..color = AppColors.canvas.withValues(alpha: .28),
    );
  }

  @override
  bool shouldRepaint(covariant _MessageWaves oldDelegate) => false;
}

class MessageCenterHeader extends StatelessWidget {
  const MessageCenterHeader({super.key, required this.onReadAll});
  final VoidCallback? onReadAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 16, 18),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final title = Semantics(
          header: true,
          child: const Text(
            '消息中心',
            style: TextStyle(
              color: AppColors.brand,
              fontSize: 26,
              height: 1.3,
              fontWeight: FontWeight.w600,
              letterSpacing: .5,
            ),
          ),
        );
        final action = TextButton.icon(
          key: const Key('messages-read-all'),
          onPressed: onReadAll,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.interactive,
            disabledForegroundColor: AppColors.interactive.withValues(
              alpha: .45,
            ),
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          ),
          icon: const Icon(Icons.done_all_rounded, size: 20),
          label: const Text(
            '全部已读',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        );
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(250)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              Align(alignment: Alignment.centerRight, child: action),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: title),
            action,
          ],
        );
      },
    ),
  );
}

class MessageCenterEmpty extends StatelessWidget {
  const MessageCenterEmpty({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
    child: Column(
      children: [
        ExcludeSemantics(
          child: Container(
            width: 66,
            height: 58,
            decoration: BoxDecoration(
              color: AppColors.canvas.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.canvas),
            ),
            child: const Icon(
              Icons.forum_outlined,
              size: 30,
              color: AppColors.homeBlue,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '暂无聊天会话',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted, fontSize: 14),
        ),
      ],
    ),
  );
}
