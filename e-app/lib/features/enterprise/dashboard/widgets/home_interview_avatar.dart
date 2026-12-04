import 'package:flutter/material.dart';

import '../../../../config/app_config.dart';
import '../../../../core/network/resource_url.dart';
import '../../../../theme/app_theme.dart';
import '../home_models.dart';

/// Both interview views share the same resource resolution and failure fallback.
class HomeInterviewAvatar extends StatelessWidget {
  const HomeInterviewAvatar({
    super.key,
    required this.interview,
    this.scheduleStyle = false,
    this.expired = false,
  });

  final HomeInterview interview;
  final bool scheduleStyle;
  final bool expired;

  @override
  Widget build(BuildContext context) {
    final url = resolveResourceUrl(
      interview.candidateAvatar,
      apiBaseUrl: AppConfig.apiBaseUrl,
    );
    final fallback = Center(
      child: Icon(
        scheduleStyle ? Icons.person_rounded : Icons.person_outline,
        color: scheduleStyle
            ? const Color(0xFF70A5EA)
            : (expired ? AppColors.textMuted : AppColors.interactive),
        size: scheduleStyle ? 27 : 21,
      ),
    );
    final borderRadius = BorderRadius.circular(scheduleStyle ? 12 : 18);
    return ExcludeSemantics(
      child: Container(
        width: scheduleStyle ? 35 : 36,
        height: scheduleStyle ? 39 : 36,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: scheduleStyle
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFE5F0FF), Color(0xFFF3F7FF)],
                )
              : null,
          color: scheduleStyle
              ? null
              : (expired ? AppColors.background : AppColors.interactiveSoft),
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: url == null
              ? fallback
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  headers: const {'Referer': 'http://localhost/'},
                  frameBuilder: (context, image, frame, synchronouslyLoaded) =>
                      synchronouslyLoaded || frame != null ? image : fallback,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
