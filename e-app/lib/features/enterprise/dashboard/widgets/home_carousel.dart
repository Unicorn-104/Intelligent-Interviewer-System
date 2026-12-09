import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../home_models.dart';
import 'home_recruiting_art.dart';

class HomeCarousel extends StatefulWidget {
  const HomeCarousel({
    super.key,
    this.identity,
    this.stats,
    this.nextInterview,
    this.interviewsLoaded = false,
  });
  final HomeIdentity? identity;
  final HomeStats? stats;
  final HomeInterview? nextInterview;
  final bool interviewsLoaded;
  @override
  State<HomeCarousel> createState() => HomeCarouselState();
}

class HomeCarouselState extends State<HomeCarousel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _controller = PageController();
  late final AnimationController _ambient;
  Timer? _timer;
  int _index = 0;
  bool _enabled = true;
  bool _foreground = true;
  bool _dragging = false;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ambient = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.valuesOf(context).enabled;
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _restart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _restart();
  }

  void _syncAmbient() {
    final animate = _enabled && _foreground && !_dragging && !_reducedMotion;
    if (animate && !_ambient.isAnimating) {
      _ambient.repeat();
    } else if (!animate && _ambient.isAnimating) {
      _ambient.stop();
    }
  }

  void _restart() {
    _syncAmbient();
    _timer?.cancel();
    if (!_enabled || !_foreground || _dragging || _reducedMotion) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          !_controller.hasClients ||
          _controller.position.isScrollingNotifier.value) {
        return;
      }
      _controller.animateToPage(
        (_index + 1) % 3,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  bool _scroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _dragging = true;
      _timer?.cancel();
      _syncAmbient();
    } else if (notification is ScrollEndNotification) {
      _dragging = false;
      _restart();
    }
    return false;
  }

  /// 由首页在 Tab 重新选中时调用：把轮播复位到第 1 页。
  ///
  /// 必须先暂停自动轮播定时器，否则复位动画可能与定时翻页竞争，导致页面
  /// 被定时器拉走；复位完成后再重启定时器。animateToPage 会触发
  /// onPageChanged(0)，由其内部 setState 同步 _index 与底部圆点。
  Future<void> resetToFirst() async {
    if (!mounted || !_controller.hasClients) return;
    // 暂停自动轮播，避免与复位动画竞争
    _timer?.cancel();
    await _controller.animateToPage(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
    // 复位完成后重启自动轮播（从当前时刻重新计时）
    if (mounted) _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ambient.dispose();
    _controller.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final interview = widget.nextInterview;
    final slides = [
      ('连接人才 · 推进招聘', '把合适的人，\n带到合适的岗位', '每一次认真沟通，都是新的可能'),
      (
        '招聘进度',
        '让合适的人，\n更快相遇',
        widget.stats?.activePositions == null
            ? '关注岗位与候选人，让沟通有序推进'
            : '当前在招 ${widget.stats!.activePositions} 个岗位，及时关注候选人进展',
      ),
      (
        '面试提醒',
        interview == null ? '下一场面试，\n从容准备' : '${interview.candidate}的面试安排',
        interview != null
            ? '${interview.timeLabel} · ${interview.position}'
            : widget.interviewsLoaded
            ? '暂无即将进行的面试，留出时间发现合适的人才'
            : '查看近期面试，提前安排每一次交流',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final compact = constraints.maxWidth < 340 || scale > 1.3;
        final height = compact ? 190.0 + (scale - 1).clamp(0, 2) * 110 : 174.0;
        return ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.homePrimary, AppColors.homeBlue],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _CarouselAmbientPainter(
                      animation: _ambient,
                      variant: _index,
                      active: _ambient.isAnimating,
                    ),
                  ),
                ),
                if (!compact)
                  const Positioned(
                    right: 4,
                    top: 8,
                    bottom: 12,
                    width: 140,
                    child: HomeRecruitingArt(),
                  ),
                NotificationListener<ScrollNotification>(
                  onNotification: _scroll,
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: 3,
                    onPageChanged: (index) => setState(() => _index = index),
                    itemBuilder: (context, index) {
                      final slide = slides[index];
                      return Padding(
                        key: ValueKey('home-carousel-page-$index'),
                        padding: EdgeInsets.fromLTRB(
                          20,
                          18,
                          compact ? 20 : 130,
                          35,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 0,
                                vertical: 0,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.canvas.withValues(alpha: 0),
                              ),
                              child: Text(
                                slide.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.canvas,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              slide.$2,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.canvas,
                                fontSize: 22,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              slide.$3,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.canvas.withValues(alpha: .86),
                                fontSize: 10,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 8,
                  bottom: 0,
                  child: Semantics(
                    label: '轮播图，第 ${_index + 1} 页，共 3 页',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: ExcludeSemantics(
                            child: Text(
                              '0${_index + 1} / 03',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: AppColors.canvas.withValues(alpha: .65),
                              ),
                            ),
                          ),
                        ),
                        for (var index = 0; index < 3; index++)
                          Semantics(
                            button: true,
                            selected: _index == index,
                            label: '第 ${index + 1} 张',
                            child: GestureDetector(
                              key: ValueKey('home-carousel-dot-$index'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _controller.animateToPage(
                                index,
                                duration: _reducedMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 350),
                                curve: Curves.easeInOutCubic,
                              ),
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Center(
                                  child: AnimatedContainer(
                                    duration: _reducedMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 220),
                                    width: _index == index ? 18 : 5,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      color: AppColors.canvas.withValues(
                                        alpha: _index == index ? .95 : .35,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Repaints only the decorative layer; copy and controls remain still.
class _CarouselAmbientPainter extends CustomPainter {
  _CarouselAmbientPainter({
    required this.animation,
    required this.variant,
    required this.active,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final int variant;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = active ? animation.value : 0.0;
    final angle = phase * math.pi * 2;
    final center = Offset(size.width * .8, size.height * .54);
    final radius = size.shortestSide * .38;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // A drifting wash adds depth without affecting text contrast.
    final light = Offset(
      size.width * (.74 + .1 * math.sin(angle)),
      size.height * (.32 + .12 * math.cos(angle)),
    );
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.canvas.withValues(alpha: .1),
          AppColors.canvas.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: light, radius: radius * 1.5));
    canvas.drawCircle(light, radius * 1.5, glow);

    switch (variant) {
      case 0:
        // Welcome: softly expanding concentric ripples.
        for (var ring = 0; ring < 3; ring++) {
          final progress = (phase + ring / 3) % 1;
          stroke.color = AppColors.canvas.withValues(
            alpha: .14 * (1 - progress),
          );
          canvas.drawCircle(center, radius * (.45 + progress * 1.1), stroke);
        }
      case 1:
        // Progress: an ascending series of gently breathing columns.
        final barWidth = size.width * .035;
        final baseline = size.height * .84;
        for (var bar = 0; bar < 6; bar++) {
          final wave = (math.sin(angle + bar * .65) + 1) / 2;
          final height = size.height * (.08 + bar * .033 + wave * .055);
          final rect = Rect.fromLTWH(
            size.width * .61 + bar * barWidth * 1.6,
            baseline - height,
            barWidth,
            height,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(4)),
            Paint()
              ..color = AppColors.canvas.withValues(alpha: .08 + wave * .07),
          );
        }
      default:
        // Reminder: a slow orbital sweep around the calendar illustration.
        stroke
          ..color = AppColors.canvas.withValues(alpha: .12)
          ..strokeWidth = 1.5;
        canvas.drawCircle(center, radius, stroke);
        stroke
          ..color = AppColors.canvas.withValues(alpha: .25)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          angle - math.pi / 2,
          math.pi * .45,
          false,
          stroke,
        );
        final dot =
            center +
            Offset(
                  math.cos(angle - math.pi / 2),
                  math.sin(angle - math.pi / 2),
                ) *
                radius;
        canvas.drawCircle(
          dot,
          3.5,
          Paint()..color = AppColors.canvas.withValues(alpha: .55),
        );
    }

    // Small floating accents provide a shared visual rhythm across all slides.
    for (var dot = 0; dot < 5; dot++) {
      final offset = Offset(
        size.width * (.55 + dot * .085),
        size.height * (.2 + (dot % 3) * .18) + math.sin(angle + dot) * 7,
      );
      canvas.drawCircle(
        offset,
        dot.isEven ? 2 : 1.5,
        Paint()..color = AppColors.canvas.withValues(alpha: .22),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CarouselAmbientPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.variant != variant ||
      oldDelegate.active != active;
}
