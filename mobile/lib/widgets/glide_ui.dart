import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/glide_theme.dart';

const glideAppIconAsset =
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png';

class AppIconMark extends StatelessWidget {
  final double size;
  final double radius;

  const AppIconMark({super.key, required this.size, this.radius = 18});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        glideAppIconAsset,
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

class GlideScaffold extends StatefulWidget {
  final Widget child;
  final bool safeArea;

  const GlideScaffold({super.key, required this.child, this.safeArea = true});

  @override
  State<GlideScaffold> createState() => _GlideScaffoldState();
}

class _GlideScaffoldState extends State<GlideScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final body = widget.safeArea ? SafeArea(child: widget.child) : widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1 + t * .35, -1),
              end: Alignment(1, .7 + t * .3),
              colors: [c.bg, c.bg2, c.bg],
              stops: const [0, .52, 1],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -100 + t * 35,
                top: -130,
                child: _GlowOrb(
                  size: 300,
                  color: c.flow.withValues(alpha: .12),
                ),
              ),
              Positioned(
                left: -130,
                bottom: -180 + t * 40,
                child: _GlowOrb(
                  size: 340,
                  color: c.flow2.withValues(alpha: .09),
                ),
              ),
              Positioned.fill(child: child!),
            ],
          ),
        );
      },
      child: body,
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 45, sigmaY: 45),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

class PrimaryButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
  });

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton>
    with SingleTickerProviderStateMixin {
  static const _buttonInk = Color(0xFF06111F);

  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();
  bool _pressed = false;

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: enabled
            ? (_) {
                setState(() => _pressed = false);
                widget.onPressed?.call();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed ? .975 : 1,
          duration: const Duration(milliseconds: 120),
          child: AnimatedOpacity(
            opacity: enabled ? 1 : .42,
            duration: const Duration(milliseconds: 180),
            child: Container(
              width: double.infinity,
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  colors: [c.flow, c.flow2],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                boxShadow: enabled
                    ? [
                        BoxShadow(
                          color: c.flow.withValues(alpha: .34),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ]
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedBuilder(
                    animation: _shine,
                    builder: (context, _) => FractionalTranslation(
                      translation: Offset(_shine.value * 2.8 - 1.4, 0),
                      child: Transform.rotate(
                        angle: -.35,
                        child: Container(
                          width: 70,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.white.withValues(alpha: .22),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, color: _buttonInk, size: 23),
                          const SizedBox(width: 10),
                        ],
                        Text(
                          widget.label,
                          style: sora(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: _buttonInk,
                            letterSpacing: -.2,
                          ),
                        ),
                      ],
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

class SecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const SecondaryButton({super.key, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    return TextButton(
      onPressed: onPressed,
      child: Text(
        label,
        style: TextStyle(
          color: c.flow,
          fontWeight: FontWeight.w800,
          fontSize: 15,
        ),
      ),
    );
  }
}

class GlideCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final bool selected;

  const GlideCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: selected ? 4 : 0,
              height: selected ? 72 : 0,
              margin: selected
                  ? EdgeInsets.only(
                      top: padding.top,
                      bottom: padding.bottom,
                      right: 14,
                    )
                  : EdgeInsets.zero,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [c.flow, c.flow2],
                ),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Expanded(
              child: Padding(
                padding: selected ? padding.copyWith(left: 0) : padding,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionDivider extends StatelessWidget {
  final EdgeInsets margin;

  const SectionDivider({
    super.key,
    this.margin = const EdgeInsets.symmetric(vertical: 18),
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    return Container(
      height: 1,
      margin: margin,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            c.ink.withValues(alpha: .18),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

class IconLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const IconLabel({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final accent = color ?? c.flow;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: accent),
        const SizedBox(width: 7),
        Text(
          label.toUpperCase(),
          style: sora(
            color: c.ink,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
          ),
        ),
      ],
    );
  }
}

class PremiumPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color? color;

  const PremiumPill({super.key, this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final accent = color ?? c.flow;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 6),
          ],
          Text(
            label.toUpperCase(),
            style: sora(
              color: c.ink,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class MetricTile extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color? color;

  const MetricTile({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final accent = color ?? c.flow;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(height: 9),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: sora(
              color: c.ink,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: -.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label.toUpperCase(),
            style: sora(
              color: c.ink3,
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: .8,
            ),
          ),
        ],
      ),
    );
  }
}
