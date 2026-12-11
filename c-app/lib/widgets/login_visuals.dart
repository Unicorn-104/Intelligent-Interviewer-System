import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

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
  const LoginWelcomeHero({super.key}) : _registration = false;
  const LoginWelcomeHero.registration({super.key}) : _registration = true;

  final bool _registration;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _registration
        ? const _RegistrationArtwork()
        : const _LoginHeroPainter(),
    child: Padding(
      padding: EdgeInsets.fromLTRB(0, _registration ? 29 : 22, 0, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomPaint(
            painter: const _WelcomeUnderline(),
            child: Text(
              _registration ? '注册账号' : '欢迎回来',
              style: const TextStyle(
                color: Color(0xFF091C4A),
                fontSize: 29,
                height: 1.4,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _registration ? '创建账号，开启你的高效求职之旅' : '登录后开启你的高效求职之旅',
            style: const TextStyle(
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

class _RegistrationArtwork extends CustomPainter {
  const _RegistrationArtwork();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 310 || size.height > 142) return;
    canvas.save();
    canvas.translate(size.width - 120, 5);
    final platform = Path()
      ..moveTo(0, 92)
      ..lineTo(62, 79)
      ..lineTo(118, 95)
      ..lineTo(55, 112)
      ..close();
    canvas.drawPath(platform, Paint()..color = const Color(0x2475ACFF));
    canvas.drawPath(
      platform,
      Paint()
        ..color = const Color(0xE6FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.save();
    canvas.translate(15, 14);
    canvas.rotate(.15);
    final card = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 76, 54),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      card.shift(const Offset(8, 4)),
      Paint()..color = const Color(0x9079A7FF),
    );
    canvas.drawShadow(Path()..addRRect(card), const Color(0x62639CF2), 7, true);
    canvas.drawRRect(
      card,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB7D8FF), Color(0xFF4C82ED)],
        ).createShader(card.outerRect),
    );
    final white = Paint()..color = const Color(0xFFF7FAFF);
    canvas.drawRRect(
      card,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(const Offset(25, 19), 6, white);
    final shoulders = Path()
      ..moveTo(13, 39)
      ..quadraticBezierTo(13, 29, 25, 29)
      ..quadraticBezierTo(37, 29, 37, 39)
      ..close();
    canvas.drawPath(shoulders, white);
    for (final y in [16.0, 25.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(45, y, 17, 3.5),
          const Radius.circular(2),
        ),
        white,
      );
    }
    canvas.drawCircle(const Offset(72, 49), 13, white);
    final plus = Paint()
      ..color = const Color(0xFF5297F0)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(67, 49), const Offset(77, 49), plus);
    canvas.drawLine(const Offset(72, 44), const Offset(72, 54), plus);
    canvas.restore();
    for (final (x, y, r) in [(105.0, 6.0, 7.0), (113.0, 16.0, 4.5)]) {
      final star = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + 1, y - 1, x + r, y)
        ..quadraticBezierTo(x + 1, y + 1, x, y + r)
        ..quadraticBezierTo(x - 1, y + 1, x - r, y)
        ..quadraticBezierTo(x - 1, y - 1, x, y - r)
        ..close();
      canvas.drawPath(star, Paint()..color = const Color(0xFF62AFFD));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RegistrationArtwork oldDelegate) => false;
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
    this.label = '登录',
  });

  final VoidCallback? onPressed;
  final bool busy;
  final String label;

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
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

class LoginBrandHeader extends StatelessWidget {
  const LoginBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF08A1FF), Color(0xFF1268FF)],
            ),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: AppColors.interactive.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(Icons.auto_awesome, color: Colors.white, size: 21),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '智聘助手',
              style: TextStyle(
                color: Color(0xFF102653),
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'AI 求职服务',
              style: TextStyle(color: Color(0xFF536B90), fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }
}

ThemeData loginFormTheme(BuildContext context) {
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Color(0xFFE6EDF8)),
  );
  return Theme.of(context).copyWith(
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFFCFDFF),
      floatingLabelBehavior: FloatingLabelBehavior.never,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      prefixIconColor: const Color(0xFF112952),
      suffixIconColor: const Color(0xFF112952),
      labelStyle: const TextStyle(color: Color(0xFF6B7E9B), fontSize: 14),
      hintStyle: const TextStyle(color: Color(0xFF8B9AB0), fontSize: 14),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.interactive, width: 1.3),
      ),
      errorBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.red),
      ),
      focusedErrorBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.red, width: 1.3),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFF0871FF),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class LoginFormPanel extends StatelessWidget {
  const LoginFormPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0B7AA8F0),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),

      child: child,
    );
  }
}
