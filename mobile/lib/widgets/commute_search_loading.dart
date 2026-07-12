import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_localizations.dart';
import '../theme/glide_theme.dart';

class _LoadingStep {
  final String titleKey;
  final String detailKey;
  final IconData icon;

  const _LoadingStep(this.titleKey, this.detailKey, this.icon);
}

const _steps = [
  _LoadingStep(
    'Loading route options',
    'Comparing paths to your destination',
    Icons.alt_route_rounded,
  ),
  _LoadingStep(
    'Checking live traffic',
    'Reading congestion along each route',
    Icons.traffic_rounded,
  ),
  _LoadingStep(
    'Analyzing drive feel',
    'Mapping stops, lights, bumps and turns',
    Icons.flag_rounded,
  ),
  _LoadingStep(
    'Matching your preferences',
    'Applying what matters most to you',
    Icons.tune_rounded,
  ),
  _LoadingStep(
    'Picking the smoothest route',
    'Choosing the best calm option right now',
    Icons.waves_rounded,
  ),
];

class CommuteSearchLoading extends StatefulWidget {
  final AppLocalizations l10n;
  final GlideColors colors;

  const CommuteSearchLoading({
    super.key,
    required this.l10n,
    required this.colors,
  });

  @override
  State<CommuteSearchLoading> createState() => _CommuteSearchLoadingState();
}

class _CommuteSearchLoadingState extends State<CommuteSearchLoading>
    with TickerProviderStateMixin {
  static const _stepDuration = Duration(milliseconds: 16000);

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5500),
  )..repeat();

  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5000),
  )..repeat();

  late final AnimationController _step = AnimationController(
    vsync: this,
    duration: _stepDuration,
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    _flow.dispose();
    _step.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final l = widget.l10n;

    return AnimatedBuilder(
      animation: Listenable.merge([_pulse, _flow, _step]),
      builder: (context, _) {
        final stepIndex =
            (_step.value * _steps.length).floor().clamp(0, _steps.length - 1);
        final step = _steps[stepIndex];
        final stepProgress = (_step.value * _steps.length) - stepIndex;

        return SizedBox(
          height: 248,
          child: Column(
            children: [
              SizedBox(
                height: 128,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    _PulseRing(
                      progress: _pulse.value,
                      color: c.flow.withValues(alpha: .18),
                      size: 118,
                    ),
                    _PulseRing(
                      progress: (_pulse.value + .35) % 1,
                      color: c.flow2.withValues(alpha: .12),
                      size: 96,
                    ),
                    CustomPaint(
                      size: const Size(112, 72),
                      painter: _RouteFlowPainter(
                        phase: _flow.value,
                        colors: c,
                      ),
                    ),
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [
                            c.flow.withValues(alpha: .22),
                            c.flow2.withValues(alpha: .16),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: c.flow.withValues(alpha: .35),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: c.flow.withValues(alpha: .28),
                            blurRadius: 18,
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                      child: Icon(step.icon, color: c.flow, size: 24),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 700),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, .12),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: Column(
                  key: ValueKey(stepIndex),
                  children: [
                    Text(
                      l.text(step.titleKey),
                      textAlign: TextAlign.center,
                      style: sora(
                        color: c.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.text(step.detailKey),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.ink2,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _StepProgressBar(
                stepCount: _steps.length,
                activeIndex: stepIndex,
                stepProgress: stepProgress,
                colors: c,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PulseRing extends StatelessWidget {
  final double progress;
  final Color color;
  final double size;

  const _PulseRing({
    required this.progress,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final scale = .72 + progress * .42;
    final opacity = (1 - progress).clamp(0.0, 1.0);
    return Transform.scale(
      scale: scale,
      child: Opacity(
        opacity: opacity,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
        ),
      ),
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  final int stepCount;
  final int activeIndex;
  final double stepProgress;
  final GlideColors colors;

  const _StepProgressBar({
    required this.stepCount,
    required this.activeIndex,
    required this.stepProgress,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(stepCount, (index) {
        final isPast = index < activeIndex;
        final isActive = index == activeIndex;
        final fill = isPast ? 1.0 : isActive ? stepProgress.clamp(0.0, 1.0) : 0.0;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: index == 0 ? 0 : 5),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 4,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: colors.line),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: fill,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [colors.flow, colors.flow2],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _RouteFlowPainter extends CustomPainter {
  final double phase;
  final GlideColors colors;

  _RouteFlowPainter({required this.phase, required this.colors});

  Path _routePath(Size size) {
    final path = Path();
    path.moveTo(size.width * .08, size.height * .72);
    path.cubicTo(
      size.width * .22,
      size.height * .18,
      size.width * .42,
      size.height * .92,
      size.width * .58,
      size.height * .42,
    );
    path.cubicTo(
      size.width * .72,
      size.height * .02,
      size.width * .86,
      size.height * .58,
      size.width * .94,
      size.height * .28,
    );
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _routePath(size);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final length = metric.length;

    final basePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = colors.line;

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
      ..shader = LinearGradient(
        colors: [
          colors.flow.withValues(alpha: .08),
          colors.flow2.withValues(alpha: .22),
          colors.flow.withValues(alpha: .08),
        ],
        stops: const [.2, .5, .8],
      ).createShader(Offset.zero & size);

    canvas.drawPath(path, basePaint);
    canvas.drawPath(path, glowPaint);

    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = colors.flow.withValues(alpha: .75);

    const dashCount = 4;
    for (var i = 0; i < dashCount; i++) {
      final t = ((phase + i / dashCount) % 1) * length;
      final start = metric.getTangentForOffset(t)?.position;
      if (start == null) continue;
      final endOffset = math.min(t + 14, length);
      final end = metric.getTangentForOffset(endOffset)?.position;
      if (end == null) continue;
      canvas.drawLine(start, end, dashPaint);
    }

    final headT = phase * length;
    final head = metric.getTangentForOffset(headT);
    if (head != null) {
      final dotPaint = Paint()..color = colors.flow2;
      final haloPaint = Paint()
        ..color = colors.flow2.withValues(alpha: .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawCircle(head.position, 7, haloPaint);
      canvas.drawCircle(head.position, 3.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RouteFlowPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.colors != colors;
  }
}
