import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_theme.dart';

/// The background stays fixed while the login content scrolls with the keyboard.
class EnterpriseLoginLayout extends StatelessWidget {
  const EnterpriseLoginLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.footer,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.loginBackground,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
    child: Scaffold(
      backgroundColor: AppColors.loginBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(
            child: IgnorePointer(child: CustomPaint(painter: _LoginBackdrop())),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  constraints.maxWidth < 380 ? 16 : 24,
                  constraints.maxHeight < 720 ? 20 : 30,
                  constraints.maxWidth < 380 ? 16 : 24,
                  32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LoginHeader(title: title, subtitle: subtitle),
                        const SizedBox(height: 22),
                        child,
                        if (footer != null) ...[
                          const SizedBox(height: 16),
                          footer!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class EnterpriseLoginSurface extends StatelessWidget {
  const EnterpriseLoginSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: AppColors.loginBlue.withValues(alpha: .09),
          blurRadius: 36,
          offset: const Offset(0, 14),
        ),
      ],
    ),
    child: Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AppColors.canvas.withValues(alpha: .86),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: AppColors.canvas.withValues(alpha: .95),
          width: 1.2,
        ),
      ),
      child: child,
    ),
  );
}

class EnterpriseLoginButton extends StatelessWidget {
  const EnterpriseLoginButton({
    super.key,
    required this.buttonKey,
    required this.onPressed,
    required this.child,
  });
  final Key buttonKey;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      gradient: onPressed == null
          ? null
          : const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.loginBlueLight,
                AppColors.loginBlue,
                AppColors.interactive,
              ],
            ),
      boxShadow: onPressed == null
          ? null
          : [
              BoxShadow(
                color: AppColors.loginBlue.withValues(alpha: .16),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
    ),
    child: FilledButton(
      key: buttonKey,
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.canvas,
        disabledBackgroundColor: AppColors.loginBorder.withValues(alpha: .6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      child: child,
    ),
  );
}

class _LoginHeader extends StatelessWidget {
  const _LoginHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 380;
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          if (!compact && !largeText)
            Positioned(
              right: -34,
              top: -32,
              width: 242,
              height: 180,
              child: ExcludeSemantics(
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, .7, 1],
                  ).createShader(bounds),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(
                    'assets/images/login-recruitment-hero.png',
                    fit: BoxFit.contain,
                    cacheWidth: 720,
                  ),
                ),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: compact ? 48 : 56,
                      height: compact ? 48 : 56,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppColors.loginBlueLight,
                            AppColors.loginBlue,
                            AppColors.brandDeep,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.loginBlue.withValues(alpha: .16),
                            blurRadius: 18,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const CustomPaint(painter: _LoginBrandMark()),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Container(
                    width: 1,
                    height: 34,
                    color: AppColors.brand.withValues(alpha: .28),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '智能面试官',
                          style: TextStyle(
                            color: AppColors.loginInk,
                            fontSize: compact ? 19 : 21,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          '企业招聘服务',
                          style: TextStyle(
                            color: AppColors.homeMuted,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 34),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.loginInk,
                  fontSize: 31,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  letterSpacing: .4,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.homeMuted,
                  fontSize: 14,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _LoginBrandMark extends CustomPainter {
  const _LoginBrandMark();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 60, size.height / 60);
    final front = Path()
      ..moveTo(13, 47)
      ..lineTo(13, 23)
      ..quadraticBezierTo(13, 21, 15, 20)
      ..lineTo(30, 14)
      ..quadraticBezierTo(33, 13, 33, 17)
      ..lineTo(33, 45)
      ..close();
    final back = Path()
      ..moveTo(33, 24)
      ..lineTo(44, 30)
      ..quadraticBezierTo(46, 31, 46, 33)
      ..lineTo(46, 48)
      ..lineTo(33, 45)
      ..close();
    canvas.drawPath(
      back,
      Paint()
        ..shader = const LinearGradient(
          colors: [AppColors.loginBlueLight, AppColors.canvas],
        ).createShader(const Rect.fromLTWH(30, 24, 18, 24)),
    );
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.canvas,
            AppColors.canvas.withValues(alpha: .48),
            AppColors.loginBlueLight,
          ],
        ).createShader(const Rect.fromLTWH(13, 14, 21, 34)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(5, 53)
        ..quadraticBezierTo(29, 36, 55, 53),
      Paint()
        ..color = AppColors.canvas
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.drawPath(
      Path()
        ..moveTo(45, 8)
        ..quadraticBezierTo(46, 15, 52, 16)
        ..quadraticBezierTo(46, 17, 45, 23)
        ..quadraticBezierTo(44, 17, 38, 16)
        ..quadraticBezierTo(44, 15, 45, 8),
      Paint()..color = AppColors.canvas,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoginBrandMark oldDelegate) => false;
}

class _LoginBackdrop extends CustomPainter {
  const _LoginBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.loginBackground,
            AppColors.primarySoft,
            AppColors.loginSky,
          ],
          stops: [0, .55, 1],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.85, -.85),
          radius: 1.05,
          colors: [
            AppColors.loginBlueLight.withValues(alpha: .18),
            AppColors.loginBlueLight.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.9, .3),
          radius: 1.1,
          colors: [
            AppColors.canvas.withValues(alpha: .72),
            AppColors.canvas.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    final wave = Path()
      ..moveTo(0, size.height - 53)
      ..cubicTo(
        size.width * .4,
        size.height - 120,
        size.width * .65,
        size.height + 30,
        size.width,
        size.height - 25,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      wave,
      Paint()..color = AppColors.canvas.withValues(alpha: .25),
    );
    final line = Path()
      ..moveTo(0, size.height - 53)
      ..cubicTo(
        size.width * .4,
        size.height - 120,
        size.width * .65,
        size.height + 30,
        size.width,
        size.height - 25,
      );
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.canvas.withValues(alpha: .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final second = Path()
      ..moveTo(0, size.height - 22)
      ..cubicTo(
        size.width * .5,
        size.height - 100,
        size.width * .72,
        size.height - 6,
        size.width,
        size.height - 65,
      );
    canvas.drawPath(
      second,
      Paint()
        ..color = AppColors.canvas.withValues(alpha: .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
  }

  @override
  bool shouldRepaint(_LoginBackdrop oldDelegate) => false;
}
