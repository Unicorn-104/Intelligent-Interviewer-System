import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

enum ProfileFeature {
  company,
  departments,
  members,
  templates,
  integrations,
  talent,
  recordings,
  reschedule,
  exams,
  proctoring,
}

/// One local atlas keeps the ten illustrations consistent and cached together.
class ProfileFeatureIcon extends StatelessWidget {
  const ProfileFeatureIcon({super.key, required this.feature, this.size = 60});
  final ProfileFeature feature;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: ClipRect(
        child: OverflowBox(
          minWidth: size * 5,
          maxWidth: size * 5,
          minHeight: size * 2,
          maxHeight: size * 2,
          alignment: Alignment(
            (feature.index % 5) / 2 - 1,
            feature.index < 5 ? -1 : 1,
          ),
          child: Image.asset(
            'assets/images/profile-feature-atlas.png',
            width: size * 5,
            height: size * 2,
            cacheWidth: 1280,
            fit: BoxFit.fill,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}

class ProfileFeatureEntry {
  const ProfileFeatureEntry({
    required this.label,
    required this.feature,
    required this.onTap,
    required this.key,
    this.badge = 0,
  });
  final String label;
  final ProfileFeature feature;
  final VoidCallback? onTap;
  final Key key;
  final int badge;
}

class ProfileFeatureGrid extends StatelessWidget {
  const ProfileFeatureGrid({super.key, required this.entries});
  final List<ProfileFeatureEntry> entries;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 2 : 4;
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 14,
        children: [
          for (final entry in entries)
            SizedBox(
              width: width,
              child: InkWell(
                key: entry.key,
                onTap: entry.onTap,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AppColors.profileBackground.withValues(
                                    alpha: .65,
                                  ),
                                  AppColors.profileSky.withValues(alpha: .55),
                                ],
                              ),
                            ),
                            child: ProfileFeatureIcon(
                              feature: entry.feature,
                              size: math.min(48, width),
                            ),
                          ),
                          if (entry.badge > 0)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Semantics(
                                label: '${entry.badge}条待处理',
                                child: Badge(
                                  backgroundColor: AppColors.error,
                                  textColor: AppColors.canvas,
                                  label: Text(
                                    entry.badge > 99 ? '99+' : '${entry.badge}',
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        entry.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: AppColors.brandDeep,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class ProfileSectionCard extends StatelessWidget {
  const ProfileSectionCard({
    super.key,
    required this.title,
    required this.children,
  });
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.canvas.withValues(alpha: .95),
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 17,
                decoration: BoxDecoration(
                  color: AppColors.interactive,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.brandDeep,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    ),
  );
}
