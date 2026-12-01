import 'package:flutter/material.dart';

import '../models/job.dart';

class JobDetailHeader extends StatelessWidget {
  const JobDetailHeader({super.key, required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _JobWorkspacePainter(),
    child: Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            job.title,
            style: const TextStyle(
              color: Color(0xFF0C214C),
              fontSize: 23,
              height: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            job.salary,
            style: const TextStyle(
              color: Color(0xFFFF790D),
              fontSize: 24,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _JobMetadata(icon: Icons.location_on_outlined, label: job.city),
              _JobMetadata(
                icon: Icons.event_available_outlined,
                label: job.experience,
              ),
              _JobMetadata(
                icon: Icons.school_outlined,
                label: job.educationLabel,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _JobMetadata extends StatelessWidget {
  const _JobMetadata({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: const Color(0xFF193B72)),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(color: Color(0xFF193B72), fontSize: 13),
        ),
      ),
    ],
  );
}

class JobDetailSectionTitle extends StatelessWidget {
  const JobDetailSectionTitle({
    super.key,
    required this.icon,
    required this.title,
  });

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: const Color(0xFF2B7FFF), size: 23),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            color: Color(0xFF0C214C),
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class JobCompanyBackdrop extends CustomPainter {
  const JobCompanyBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    for (var index = 0; index < 5; index++) {
      final height = size.height * (0.3 + (index * 3 % 5) * 0.13);
      final rect = Rect.fromLTWH(
        index * size.width / 5,
        size.height - height,
        size.width / 6,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x65CEE7FF), Color(0x05CEE7FF)],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(covariant JobCompanyBackdrop oldDelegate) => false;
}

class _JobWorkspacePainter extends CustomPainter {
  const _JobWorkspacePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final width = (size.width * 0.47).clamp(100.0, 175.0);
    canvas.save();
    canvas.translate(size.width - width + 8, size.height - width * 0.66);
    canvas.scale(width / 175);
    const JobCompanyBackdrop().paint(canvas, const Size(175, 110));
    canvas.save();
    canvas.translate(30, 8);
    canvas.skew(-0.15, 0);
    final screen = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 112, 75),
      const Radius.circular(7),
    );
    canvas.drawShadow(
      Path()..addRRect(screen),
      const Color(0x4483B8EF),
      5,
      false,
    );
    canvas.drawRRect(
      screen,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF83B9FF), Color(0xFF377FFE)],
        ).createShader(screen.outerRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(5, 13, 102, 57),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFDFEFFF),
    );
    for (var index = 0; index < 3; index++) {
      canvas.drawCircle(
        Offset(10.0 + index * 7, 7),
        2,
        Paint()..color = const Color(0xFFDBEFFF),
      );
    }
    final code = Paint()
      ..color = const Color(0xFF83BEFC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(38, 30)
        ..lineTo(26, 41)
        ..lineTo(38, 52),
      code,
    );
    canvas.drawPath(
      Path()
        ..moveTo(72, 30)
        ..lineTo(84, 41)
        ..lineTo(72, 52),
      code,
    );
    canvas.drawLine(const Offset(62, 27), const Offset(51, 55), code);
    canvas.restore();
    final base = Path()
      ..moveTo(20, 83)
      ..lineTo(129, 83)
      ..lineTo(151, 96)
      ..lineTo(0, 96)
      ..close();
    canvas.drawPath(base, Paint()..color = const Color(0xFF9DCFFF));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 95, 151, 5),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF77B6FA),
    );
    final cup = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFF1FAFF), Color(0xFF7DB9F1)],
      ).createShader(const Rect.fromLTWH(137, 74, 24, 29));
    canvas.drawCircle(
      const Offset(162, 87),
      7,
      Paint()
        ..color = const Color(0xFF7DB9F1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(135, 75, 25, 28),
        const Radius.circular(7),
      ),
      cup,
    );
    canvas.drawOval(
      const Rect.fromLTWH(135, 72, 25, 8),
      Paint()..color = const Color(0xFFB5DCFF),
    );
    canvas.drawOval(
      const Rect.fromLTWH(138, 74, 19, 4),
      Paint()..color = const Color(0xFF5599E8),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _JobWorkspacePainter oldDelegate) => false;
}
