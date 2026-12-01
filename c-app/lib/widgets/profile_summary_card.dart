import 'package:flutter/material.dart';

import '../features/profile/domain/user_profile.dart';
import '../features/profile/presentation/profile_avatar.dart';

class ProfileSummaryCard extends StatelessWidget {
  const ProfileSummaryCard({
    super.key,
    required this.profile,
    required this.onEdit,
  });

  final UserProfile profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final role = profile.targetDirection?.isNotEmpty == true
        ? profile.targetDirection!
        : '求职方向待完善';
    final summary = profile.workYears > 0
        ? '$role  |  ${profile.workYears}年经验'
        : role;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF70B6FF), Color(0xFF1477FC), Color(0xFF65CEFF)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: Semantics(
            button: true,
            label: '编辑个人资料与求职状态',
            child: InkWell(
              onTap: onEdit,
              child: Stack(
                children: [
                  CustomPaint(
                    painter: const _ProfileSummaryArtwork(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) => Row(
                          children: [
                            ProfileAvatar(
                              avatar: profile.avatar,
                              name: profile.nickName,
                              radius: 28,
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF176EEB),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    profile.nickName.isEmpty
                                        ? profile.userName
                                        : profile.nickName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      height: 1.3,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Tooltip(
                                    message: summary,
                                    child: Text(
                                      summary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Tooltip(
                                    message: '修改求职状态：${profile.statusLabel}',
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEBF7FF),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.circle,
                                            size: 6,
                                            color: profile.currentStatus == null
                                                ? const Color(0xFF94A3B8)
                                                : const Color(0xFF00C98B),
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              profile.statusLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF0956D5),
                                                fontSize: 11,
                                                height: 1.4,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          const Icon(
                                            Icons.keyboard_arrow_down,
                                            size: 13,
                                            color: Color(0xFF0956D5),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: constraints.maxWidth * 0.26),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      tooltip: '编辑资料',
                      onPressed: onEdit,
                      style: IconButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        minimumSize: const Size(36, 36),
                        padding: const EdgeInsets.all(8),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileSummaryArtwork extends CustomPainter {
  const _ProfileSummaryArtwork();

  @override
  void paint(Canvas canvas, Size size) {
    final shine = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.7, 0)
      ..quadraticBezierTo(
        size.width * 0.4,
        size.height * 0.23,
        0,
        size.height * 0.09,
      )
      ..close();
    canvas.drawPath(shine, Paint()..color = const Color(0x22FFFFFF));
    for (var index = 0; index < 8; index++) {
      final height = size.height * (0.22 + (index * 7 % 5) * 0.12);
      final rect = Rect.fromLTWH(
        size.width * (0.51 + index * 0.06),
        size.height - height,
        size.width * 0.04,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x30B9E9FF), Color(0x06B9E9FF)],
          ).createShader(rect),
      );
    }
    canvas.save();
    final scale = (size.width / 350).clamp(0.75, 1.15);
    canvas.translate(size.width - 65 * scale, size.height * 0.47);
    canvas.scale(scale);
    canvas.rotate(0.16);
    final sheet = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-34, -33, 58, 70),
      const Radius.circular(6),
    );
    canvas.drawShadow(
      Path()..addRRect(sheet),
      const Color(0xA52A53EB),
      8,
      false,
    );
    canvas.drawRRect(
      sheet.shift(const Offset(4, 5)),
      Paint()..color = const Color(0xFF8FC7FF),
    );
    canvas.drawRRect(
      sheet,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFCEECFF)],
        ).createShader(sheet.outerRect),
    );
    canvas.drawCircle(
      const Offset(-20, -18),
      5,
      Paint()..color = const Color(0xFF78ADFF),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-28, -12, 16, 8),
      Paint()..color = const Color(0xFF78ADFF),
    );
    final line = Paint()
      ..color = const Color(0xFF97C3FF)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-5, -20), const Offset(12, -20), line);
    canvas.drawLine(const Offset(-5, -11), const Offset(6, -11), line);
    for (var index = 0; index < 3; index++) {
      canvas.drawLine(
        Offset(-23, 3.0 + index * 9),
        Offset(index.isEven ? 11 : 4, 3.0 + index * 9),
        line,
      );
    }
    canvas.restore();
    canvas.save();
    canvas.translate(size.width - 65 * scale, size.height * 0.47);
    canvas.scale(scale);
    canvas.rotate(-0.18);
    canvas.drawOval(
      const Rect.fromLTWH(-53, -2, 98, 25),
      Paint()
        ..color = const Color(0x83B9F0FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final lens = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFA0F0FF), Color(0xFF2653F5)],
      ).createShader(const Rect.fromLTWH(6, 7, 40, 40));
    canvas.drawLine(
      const Offset(34, 39),
      const Offset(47, 54),
      Paint()
        ..color = const Color(0xFF2856EC)
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(22, 27),
      17,
      Paint()..color = const Color(0x50EAF9FF),
    );
    canvas.drawCircle(
      const Offset(22, 27),
      17,
      lens
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ProfileSummaryArtwork oldDelegate) => false;
}
