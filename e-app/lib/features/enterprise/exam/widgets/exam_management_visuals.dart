import 'package:flutter/material.dart';

/// 笔试管理页的浅蓝渐变底，参考题库设计稿的柔和环境光。
class ExamManagementBackground extends StatelessWidget {
  const ExamManagementBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF9FBFF), Color(0xFFEAF3FF), Color(0xFFF7FAFF)],
          stops: [0, .55, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            top: -120,
            right: -90,
            child: _AmbientBlob(size: 300, color: Color(0x337FB2FF)),
          ),
          const Positioned(
            top: 120,
            left: -120,
            child: _AmbientBlob(size: 260, color: Color(0x1F8ED0FF)),
          ),
          const Positioned(
            bottom: -140,
            right: 20,
            child: _AmbientBlob(size: 280, color: Color(0x1F6DA9FF)),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientBlob extends StatelessWidget {
  const _AmbientBlob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
