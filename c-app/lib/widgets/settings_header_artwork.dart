import 'package:flutter/material.dart';

class SettingsHeaderArtwork extends StatelessWidget {
  const SettingsHeaderArtwork({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _SettingsCityPainter())),
          Positioned(
            right: 30,
            bottom: 3,
            child: Icon(Icons.settings, size: 51, color: Color(0xFFB4D5FF)),
          ),
          Positioned(
            right: 75,
            bottom: 38,
            child: Icon(Icons.settings, size: 24, color: Color(0xFFDCEBFF)),
          ),
        ],
      ),
    ),
  );
}

class _SettingsCityPainter extends CustomPainter {
  const _SettingsCityPainter();

  @override
  void paint(Canvas canvas, Size size) {
    for (var index = 0; index < 9; index++) {
      final height = size.height * (0.2 + (index * 7 % 6) * 0.09);
      final rect = Rect.fromLTWH(
        index * size.width / 9,
        size.height - height,
        size.width / 10,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x88C6DFFF), Color(0x06C6DFFF)],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SettingsCityPainter oldDelegate) => false;
}
