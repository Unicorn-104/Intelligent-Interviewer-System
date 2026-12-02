import 'package:flutter/material.dart';

class LoginPageArtwork extends CustomPainter {
  const LoginPageArtwork();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.85, -0.65),
          radius: 1.05,
          colors: [Color(0xFFDCE9FF), Color(0x00FFFFFF)],
        ).createShader(Offset.zero & size),
    );
    final height = size.height * 0.17;
    final first = Path()
      ..moveTo(0, size.height - height * 0.65)
      ..cubicTo(
        size.width * 0.3,
        size.height - height,
        size.width * 0.6,
        size.height + height * 0.1,
        size.width,
        size.height - height * 0.15,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(first, Paint()..color = const Color(0x2B79AAFF));
    final second = Path()
      ..moveTo(0, size.height)
      ..cubicTo(
        size.width * 0.4,
        size.height + height * 0.15,
        size.width * 0.73,
        size.height - height * 1.3,
        size.width,
        size.height - height * 1.2,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(second, Paint()..color = const Color(0x22649EFF));
  }

  @override
  bool shouldRepaint(covariant LoginPageArtwork oldDelegate) => false;
}

class LoginWelcomeHero extends StatelessWidget {
  const LoginWelcomeHero({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _LoginHeroPainter(),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomPaint(
            painter: const _WelcomeUnderline(),
            child: const Text(
              '欢迎回来',
              style: TextStyle(
                color: Color(0xFF091C4A),
                fontSize: 29,
                height: 1.4,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '登录后开启你的高效求职之旅',
            style: TextStyle(
              color: Color(0xFF536B90),
              fontSize: 14,
              height: 1.6,
            ),
          ),
        ],
      ),
    ),
  );
}

class _WelcomeUnderline extends CustomPainter {
  const _WelcomeUnderline();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - 1)
        ..quadraticBezierTo(
          size.width * 0.43,
          size.height + 2,
          size.width * 0.7,
          size.height - 1,
        )
        ..quadraticBezierTo(
          size.width * 0.91,
          size.height - 5,
          size.width,
          size.height - 1,
        ),
      Paint()
        ..color = const Color(0x8864BFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _WelcomeUnderline oldDelegate) => false;
}

class _LoginHeroPainter extends CustomPainter {
  const _LoginHeroPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 350).clamp(0.7, 1.15);
    canvas.save();
    canvas.translate(size.width - 61 * scale, size.height * 0.43);
    canvas.scale(scale);
    final platform = Path()
      ..moveTo(-53, 55)
      ..lineTo(20, 42)
      ..lineTo(61, 55)
      ..lineTo(-6, 72)
      ..close();
    canvas.drawShadow(platform, const Color(0x657BA9F9), 9, false);
    canvas.drawPath(platform, Paint()..color = const Color(0x66C6DCFF));
    canvas.drawPath(
      platform,
      Paint()
        ..color = const Color(0xBBFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.save();
    canvas.rotate(0.12);
    canvas.skew(-0.12, 0);
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-34, -35, 66, 72),
      const Radius.circular(12),
    );
    canvas.drawShadow(
      Path()..addRRect(tile),
      const Color(0x776C9DF5),
      7,
      false,
    );
    canvas.drawRRect(
      tile.shift(const Offset(5, 2)),
      Paint()..color = const Color(0xFF8DBAFF),
    );
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD2E7FF), Color(0xFF5B92FF), Color(0xFF9DC8FF)],
        ).createShader(tile.outerRect),
    );
    canvas.drawRRect(
      tile,
      Paint()
        ..color = const Color(0xDFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _star(canvas, const Offset(-5, -3), 14);
    _star(canvas, const Offset(14, -19), 7);
    _star(canvas, const Offset(11, 17), 7);
    canvas.restore();
    canvas.rotate(-0.3);
    canvas.drawOval(
      const Rect.fromLTWH(-61, -7, 123, 33),
      Paint()
        ..color = const Color(0x998DBAFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.restore();
  }

  void _star(Canvas canvas, Offset center, double radius) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final path = Path()
      ..moveTo(0, -radius)
      ..quadraticBezierTo(radius * 0.22, -radius * 0.22, radius, 0)
      ..quadraticBezierTo(radius * 0.22, radius * 0.22, 0, radius)
      ..quadraticBezierTo(-radius * 0.22, radius * 0.22, -radius, 0)
      ..quadraticBezierTo(-radius * 0.22, -radius * 0.22, 0, -radius)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LoginHeroPainter oldDelegate) => false;
}

class LoginSubmitButton extends StatelessWidget {
  const LoginSubmitButton({
    super.key,
    required this.onPressed,
    this.busy = false,
  });

  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final active = onPressed != null || busy;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: active
            ? const LinearGradient(
                colors: [
                  Color(0xFF159CFF),
                  Color(0xFF0868FF),
                  Color(0xFF526FFF),
                ],
              )
            : null,
        color: active ? null : const Color(0xFFE2E9F4),
        borderRadius: BorderRadius.circular(16),
        boxShadow: active
            ? const [
                BoxShadow(
                  color: Color(0x3071ADFF),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: const Color(0xFF8D9BB0),
          shadowColor: Colors.transparent,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text(
                '登录',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}
