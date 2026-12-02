import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

class ExamPageBackground extends CustomPainter {
  const ExamPageBackground();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xFFFBFDFF));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.8, -0.8),
          radius: 1.3,
          colors: [Color(0xFFDCE9FF), Color(0x00F5F9FF)],
        ).createShader(rect),
    );
    final top = Path()
      ..moveTo(0, 65)
      ..cubicTo(size.width * .4, 185, size.width * .65, -15, size.width, 110)
      ..lineTo(size.width, 0)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(top, Paint()..color = const Color(0xFFEAF2FF));
    final bottom = Path()
      ..moveTo(0, size.height - 58)
      ..cubicTo(
        size.width * .3,
        size.height - 105,
        size.width * .55,
        size.height + 25,
        size.width,
        size.height - 64,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(bottom, Paint()..color = const Color(0xFFEAF2FF));
    final wave = Path()
      ..moveTo(0, size.height - 18)
      ..cubicTo(
        size.width * .4,
        size.height + 20,
        size.width * .65,
        size.height - 125,
        size.width,
        size.height - 38,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      wave,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x66FFFFFF), Color(0xFFDCE9FF)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant ExamPageBackground oldDelegate) => false;
}

class ExamHero extends StatelessWidget {
  const ExamHero({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 144,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          right: -8,
          top: 0,
          bottom: 0,
          width: 165,
          child: ExcludeSemantics(
            child: CustomPaint(painter: _ExamHeroPainter()),
          ),
        ),
        Positioned(
          left: 8,
          top: 22,
          right: 100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '在线笔试',
                style: TextStyle(
                  color: AppColors.brandDeep,
                  fontSize: 31,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '完成笔试，展现你的专业能力',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.bodySoft),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ExamHeroPainter extends CustomPainter {
  const _ExamHeroPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 180);
    canvas.drawOval(
      const Rect.fromLTWH(12, 140, 156, 28),
      Paint()..color = const Color(0xFFCDDEFF),
    );
    canvas.save();
    canvas.translate(33, 11);
    canvas.rotate(.13);
    final paper = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 118, 144),
      const Radius.circular(12),
    );
    canvas.drawShadow(
      Path()..addRRect(paper),
      const Color(0xFF6D9DEB),
      12,
      false,
    );
    canvas.drawRRect(
      paper,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFF1F6FF)],
        ).createShader(paper.outerRect),
    );
    for (var i = 0; i < 3; i++) {
      final y = 29.0 + i * 36;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(14, y, 19, 19),
          const Radius.circular(4),
        ),
        Paint()
          ..color = i < 2 ? AppColors.interactive : const Color(0xFFDCE9FF),
      );
      if (i < 2) {
        canvas.drawPath(
          Path()
            ..moveTo(18, y + 10)
            ..lineTo(22, y + 14)
            ..lineTo(29, y + 5),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(43, y + 3, 59, 5),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFFCCDEFF),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(43, y + 13, 35, 4),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFFE2ECFF),
      );
    }
    canvas.restore();
    canvas.save();
    canvas.translate(156, 48);
    canvas.rotate(.58);
    final pen = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 14, 91),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      pen,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF8FBEFF), Color(0xFF0872FF), Color(0xFF4C94FF)],
        ).createShader(pen.outerRect),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 55, 14, 7),
      Paint()..color = const Color(0xFFC9E0FF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 88)
        ..lineTo(7, 109)
        ..lineTo(14, 88)
        ..close(),
      Paint()..color = const Color(0xFF96BEFF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(4, 101)
        ..lineTo(7, 109)
        ..lineTo(10, 101)
        ..close(),
      Paint()..color = AppColors.brand,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ExamHeroPainter oldDelegate) => false;
}

class ExamPrimaryButton extends StatelessWidget {
  const ExamPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.trailing = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool trailing;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(30),
      gradient: onPressed == null
          ? null
          : const LinearGradient(
              colors: [Color(0xFF369DFF), Color(0xFF086BFF), Color(0xFF267FFF)],
            ),
      color: onPressed == null ? AppColors.hairline : null,
      boxShadow: onPressed == null
          ? []
          : const [
              BoxShadow(
                color: Color(0x282B7FFF),
                blurRadius: 18,
                offset: Offset(0, 7),
              ),
            ],
    ),
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label)),
          if (trailing) ...[
            const SizedBox(width: 10),
            const Icon(Icons.arrow_forward, size: 23),
          ],
        ],
      ),
    ),
  );
}
