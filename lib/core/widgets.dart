import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'format.dart';
import 'styling.dart';
import 'theme.dart';

/// Centers content and caps its width on large screens.
class ContentWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ContentWidth(
      {super.key, required this.child, this.maxWidth = Breakpoints.maxContent});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

/// Fades + slides its child in; [index] staggers siblings.
///
/// When [MediaQuery.disableAnimations] is on (reduce motion), the child is
/// shown immediately with no fade or slide. Durations are 150-400 ms and the
/// stagger is capped so long lists never keep content hidden for long.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration duration;
  final Offset beginOffset;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = AppMotion.enter,
    this.beginOffset = const Offset(0, 0.08),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _animation =
      CurvedAnimation(parent: _controller, curve: AppMotion.easeOut);
  Timer? _staggerTimer;
  bool _reduced = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduced(context);
    if (reduced == _reduced) {
      if (!reduced &&
          !_started &&
          _staggerTimer == null &&
          _controller.value == 0) {
        _schedule();
      }
      return;
    }
    _reduced = reduced;
    if (reduced) {
      // Final state, no animation, pending stagger cancelled.
      _controller.stop();
      _controller.value = 1;
      _staggerTimer?.cancel();
      _staggerTimer = null;
    } else if (!_started) {
      _controller.value = 0;
      _schedule();
    } else {
      // Motion was re-enabled while reduced: restart cleanly.
      _controller.value = 0;
      _started = false;
      _schedule();
    }
    setState(() {});
  }

  void _schedule() {
    if (_reduced) {
      _controller.value = 1;
      return;
    }
    _staggerTimer?.cancel();
    _staggerTimer = Timer(AppMotion.staggerDelay(widget.index), () {
      if (!mounted || _reduced) return;
      _started = true;
      _controller.forward();
    });
  }

  @override
  void didUpdateWidget(FadeSlideIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      if (!_started) _schedule();
    }
    if (oldWidget.index != widget.index && !_started) _schedule();
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduced) return widget.child;
    return FadeTransition(
      opacity: _animation,
      child: SlideTransition(
        position: Tween(
          begin: widget.beginOffset,
          end: Offset.zero,
        ).animate(_animation),
        child: widget.child,
      ),
    );
  }
}

/// Counts to [value] over 150-400 ms and eases when [value] changes.
///
/// With reduced motion ([MediaQuery.disableAnimations]) the final value is
/// shown immediately. Semantics expose the final value only, so screen
/// readers do not hear every intermediate frame.
class AnimatedCounter extends StatefulWidget {
  final num value;
  final String Function(num value)? formatter;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final Duration duration;

  const AnimatedCounter({
    super.key,
    required this.value,
    this.formatter,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.duration = AppMotion.enter,
  });

  @override
  State<AnimatedCounter> createState() => _AnimatedCounterState();
}

class _AnimatedCounterState extends State<AnimatedCounter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _t =
      Tween<double>(begin: 0, end: 1).animate(_controller);
  double _from = 0;
  double _to = 0;
  bool _reduced = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _to = widget.value.toDouble();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncReducedMotion();
  }

  void _syncReducedMotion() {
    final reduced = AppMotion.reduced(context);
    if (reduced == _reduced) {
      // First frame (or a dependency change before the first tick): start.
      if (!reduced && !_started && _controller.value == 0) {
        _controller.value = 0;
        _from = 0;
        _to = widget.value.toDouble();
        _controller.forward(from: 0);
        _started = true;
      }
      return;
    }
    _reduced = reduced;
    if (reduced) {
      _controller.stop();
      _controller.value = 1;
      _started = true;
    } else if (!_started) {
      _controller.value = 0;
      _from = 0;
      _to = widget.value.toDouble();
      _controller.forward(from: 0);
      _started = true;
    } else {
      // Motion was re-enabled: continue from the current displayed value.
      final current = _current;
      _controller.value = 0;
      _from = current;
      _to = widget.value.toDouble();
      _controller.forward(from: 0);
      _started = true;
    }
    setState(() {});
  }

  double get _current => _from + (_to - _from) * _controller.value;

  void _goTo(double target) {
    if (_reduced) {
      _from = _to = target;
      _controller.value = 1;
      return;
    }
    final current = _current;
    if ((target - current).abs() < 0.5) {
      _from = _to = target;
      _controller.value = 1;
      return;
    }
    _from = current;
    _to = target;
    _controller.forward(from: 0);
    _started = true;
  }

  @override
  void didUpdateWidget(AnimatedCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _goTo(widget.value.toDouble());
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
  }

  String _text(double value) =>
      '${widget.prefix}${widget.formatter?.call(value) ?? money(value)}${widget.suffix}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final shown = _reduced ? widget.value.toDouble() : _current;
        return Semantics(
          label: _text(widget.value.toDouble()),
          child: ExcludeSemantics(
            child: Text(_text(shown),
                style: (widget.style ?? const TextStyle())
                    .copyWith(fontFamily: AppColors.numberFont(context))),
          ),
        );
      },
    );
  }
}

/// Counts up to [value] and animates smoothly whenever it changes.
///
/// Uses [AnimatedCounter] with KSh formatting and the app's standard duration.
class AnimatedMoney extends StatelessWidget {
  final double value;
  final TextStyle? style;
  final String prefix;
  final Duration duration;

  const AnimatedMoney({
    super.key,
    required this.value,
    this.style,
    this.prefix = 'KSh ',
    this.duration = AppMotion.enter,
  });

  @override
  Widget build(BuildContext context) => AnimatedCounter(
        value: value,
        prefix: prefix,
        style: style,
        duration: duration,
        formatter: (v) => money(v),
      );
}

class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  const SoftCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.card,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: color ?? cs.surfaceContainer,
      elevation: theme.brightness == Brightness.dark ? 0 : AppCard.elevation,
      shadowColor: AppCard.shadow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.card,
        side: AppCard.border(theme),
      ),
      clipBehavior: Clip.antiAlias,
      child:
          InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Gradient card with decorative shapes. Children should use the scheme's
/// on-colour (for example white in the default theme).
class HeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const HeroCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.hero(context),
        borderRadius: AppRadius.card,
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: AppColors.heroShadow(context).withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      // Drawn over the gradient, so the outline is not hidden beneath it.
      foregroundDecoration: dark
          ? BoxDecoration(
              borderRadius: AppRadius.card,
              border: Border.fromBorderSide(AppCard.border(theme)),
            )
          : null,
      child: ClipRRect(
        borderRadius: AppRadius.card,
        child: CustomPaint(
          painter: HeroPainter(overlayColor: AppColors.onHero(context)),
          child: Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: TextStyle(color: AppColors.onHero(context)),
              child: IconTheme.merge(
                  data: IconThemeData(color: AppColors.onHero(context)),
                  child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class HeroPainter extends CustomPainter {
  /// Colour of the decorative highlights. Defaults to white for direct use
  /// outside a [HeroCard]; [HeroCard] passes the scheme's on-colour.
  final Color? overlayColor;

  const HeroPainter({this.overlayColor});

  @override
  void paint(Canvas canvas, Size s) {
    final overlay = overlayColor ?? const Color(0xFFFFFFFF);
    final p = Paint()..color = overlay.withValues(alpha: 0.08);
    canvas.drawCircle(
        Offset(s.width * 0.92, s.height * 0.05), s.shortestSide * 0.55, p);
    canvas.drawCircle(
        Offset(s.width * 1.02, s.height * 0.95), s.shortestSide * 0.38, p);
    canvas.drawCircle(
        Offset(s.width * 0.05, s.height * 1.05),
        s.shortestSide * 0.32,
        Paint()..color = overlay.withValues(alpha: 0.05));
    final wave = Path()
      ..moveTo(0, s.height * 0.78)
      ..quadraticBezierTo(
          s.width * 0.3, s.height * 0.62, s.width * 0.55, s.height * 0.8)
      ..quadraticBezierTo(
          s.width * 0.8, s.height * 0.98, s.width, s.height * 0.76)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(wave, Paint()..color = overlay.withValues(alpha: 0.05));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: Row(children: [
          Expanded(
              child:
                  Text(title, style: Theme.of(context).textTheme.titleMedium)),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// Illustrated empty state with an optional action.
///
/// The icon animation is 240 ms and is skipped entirely when animations are
/// disabled. The action button meets the 48 dp touch-target minimum.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = AppMotion.reduced(context);
    final badge = Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 128,
          height: 128,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
        ),
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
        ),
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.hero(context),
            boxShadow: [
              BoxShadow(
                color: AppColors.heroShadow(context).withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(icon, color: AppColors.onHero(context), size: 30),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxxl),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (reduced)
          badge
        else
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: AppMotion.enter,
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: badge,
          ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        if (actionLabel != null) ...[
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            style: AppTouch.button,
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
        ],
      ]),
    );
  }
}

/// Failure state with a retry action.
///
/// Used in place of a raw exception string. The message reassures the user
/// that local data is safe and the button gives them a way forward without
/// leaving the screen.
class ScreenError extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  final String actionLabel;

  const ScreenError({
    super.key,
    this.message =
        'Could not load this screen. Your data is safe on this device.',
    this.onRetry,
    this.actionLabel = 'Try again',
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.error_outline_rounded, size: 48, color: cs.error),
            const SizedBox(height: 12),
            Text(
              'Something went wrong',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Rounded progress bar that animates to [value] (0..1).
///
/// Reduced motion shows the final value immediately.
class AnimatedBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  final Color? track;
  final Duration duration;

  const AnimatedBar(
      {super.key,
      required this.value,
      required this.color,
      this.height = 8,
      this.track,
      this.duration = AppMotion.enter});

  @override
  Widget build(BuildContext context) {
    final bg = track ?? Theme.of(context).colorScheme.surfaceContainerHighest;
    final target = value.clamp(0.0, 1.0);
    if (AppMotion.reduced(context)) return _bar(bg, target);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: AppMotion.duration(context, duration),
      curve: AppMotion.easeOut,
      builder: (_, v, __) => _bar(bg, v),
    );
  }

  Widget _bar(Color bg, double v) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Stack(children: [
          Container(height: height, color: bg),
          FractionallySizedBox(
            widthFactor: v,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.7), color]),
                borderRadius: BorderRadius.circular(height),
              ),
            ),
          ),
        ]),
      );
}

/// Circular progress ring with a centre widget.
///
/// Reduced motion shows the final fraction immediately.
class RingGauge extends StatelessWidget {
  final double value; // 0..1 (clamped)
  final Color color;
  final Color? track;
  final double size;
  final double stroke;
  final Widget? child;
  final Duration duration;

  const RingGauge({
    super.key,
    required this.value,
    required this.color,
    this.track,
    this.size = 96,
    this.stroke = 10,
    this.child,
    this.duration = AppMotion.moderate,
  });

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    if (AppMotion.reduced(context)) {
      return SizedBox(
        width: size,
        height: size,
        child: _gauge(context, target),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target),
        duration: AppMotion.duration(context, duration),
        curve: AppMotion.easeOut,
        builder: (_, v, __) => _gauge(context, v),
      ),
    );
  }

  Widget _gauge(BuildContext context, double v) => CustomPaint(
        painter: _RingPainter(
            v,
            color,
            track ?? Theme.of(context).colorScheme.surfaceContainerHighest,
            stroke),
        child: Center(child: child),
      );
}

class _RingPainter extends CustomPainter {
  final double v;
  final Color color, track;
  final double stroke;
  _RingPainter(this.v, this.color, this.track, this.stroke);

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, s.width - stroke, s.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (v > 0) {
      canvas.drawArc(
          rect, -math.pi / 2, math.pi * 2 * v, false, base..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) =>
      o.v != v || o.color != color || o.track != track;
}

/// Round icon badge tinted with [color].
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge(
      {super.key, required this.icon, required this.color, this.size = 44});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(size * 0.34),
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

/// Animated shine sweep over [child], e.g. a loading placeholder.
///
/// The sweep loops in 400 ms and is static (just [child]) when animations are
/// disabled. [child] should have a bounded size.
class Shimmer extends StatefulWidget {
  final Widget child;
  final double sweep;
  final Duration duration;

  const Shimmer({
    super.key,
    required this.child,
    this.sweep = 0.6,
    this.duration = AppMotion.shimmer,
  });

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _t = Tween<double>(begin: 0, end: 1).animate(
    CurvedAnimation(parent: _controller, curve: Curves.linear),
  );
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduced(context);
    if (reduced == _reduced) return;
    _reduced = reduced;
    if (reduced) {
      _controller.stop();
    } else {
      _controller.repeat();
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      if (!_reduced) _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduced) return widget.child;
    final overlay = Theme.of(context).colorScheme.onSurface;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _t,
              builder: (context, _) => CustomPaint(
                painter: _ShimmerPainter(_t.value, overlay, widget.sweep),
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ShimmerPainter extends CustomPainter {
  final double t;
  final Color overlay;
  final double sweep;

  _ShimmerPainter(this.t, this.overlay, this.sweep);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || t <= 0 || t >= 1) return;
    final band = size.width * sweep;
    final start = -band + (size.width + band * 2) * t;
    final gradient = LinearGradient(
      colors: [
        overlay.withValues(alpha: 0),
        overlay.withValues(alpha: 0.45),
        overlay.withValues(alpha: 0),
      ],
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    );
    canvas.save();
    canvas.translate(start, 0);
    final rect = Rect.fromLTWH(0, 0, band, size.height);
    final paint = Paint()..shader = gradient.createShader(rect);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ShimmerPainter old) =>
      old.t != t || old.overlay != overlay || old.sweep != sweep;
}

/// A single rounded placeholder bar. Set [shimmer] false for a static block
/// (reduced motion or purely decorative placeholders).
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final bool shimmer;

  const SkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius = AppRadius.sm,
    this.shimmer = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
    return shimmer ? Shimmer(child: base) : base;
  }
}

/// Column of shimmer placeholders, e.g. while a list loads.
class SkeletonList extends StatelessWidget {
  final int rows;
  final double height;
  final double horizontalPadding;
  final double itemSpacing;
  final double? width;

  const SkeletonList({
    super.key,
    this.rows = 4,
    this.height = 18,
    this.horizontalPadding = AppSpacing.lg,
    this.itemSpacing = AppSpacing.md,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows; i++) ...[
            if (i > 0) SizedBox(height: itemSpacing),
            SkeletonBox(width: width, height: height),
          ],
        ],
      ),
    );
  }
}

/// Full-panel loading state with a short message. Pass [child] for custom
/// content (a spinner variant, a chart skeleton, etc.).
class LoadingState extends StatelessWidget {
  final String message;
  final Widget? child;

  const LoadingState({
    super.key,
    this.message = 'Loading…',
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            child ??
                const SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Error state with a single clear next action (usually retry). The action
/// button meets the 48 dp touch-target minimum.
class ErrorState extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? detail;
  final IconData icon;

  const ErrorState({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.detail,
    this.icon = Icons.error_outline,
  });

  /// Convenience constructor for the common "try again" case.
  static ErrorState retry({
    Key? key,
    required String message,
    required VoidCallback onRetry,
    String label = 'Try again',
  }) =>
      ErrorState(
        key: key,
        message: message,
        actionLabel: label,
        onAction: onRetry,
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasAction = actionLabel != null && onAction != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(AppRadius.xxl),
              ),
              child: Icon(icon, size: 40, color: cs.onErrorContainer),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (detail != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
            if (hasAction) ...[
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                style: AppTouch.button,
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A list whose rows fade/slide in with a stagger, built on [FadeSlideIn].
class StaggeredListView extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsets? padding;
  final bool shrinkWrap;
  final ScrollPhysics? physics;
  final Duration duration;

  const StaggeredListView({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding,
    this.shrinkWrap = false,
    this.physics,
    this.duration = AppMotion.enter,
  });

  @override
  Widget build(BuildContext context) => ListView.builder(
        padding: padding,
        shrinkWrap: shrinkWrap,
        physics: physics,
        itemCount: itemCount,
        itemBuilder: (context, index) => FadeSlideIn(
          index: index,
          duration: duration,
          child: itemBuilder(context, index),
        ),
      );
}

/// A column whose children fade/slide in with a stagger (fixed-height layouts).
class StaggeredColumn extends StatelessWidget {
  final List<Widget> children;
  final MainAxisSize mainAxisSize;
  final CrossAxisAlignment crossAxisAlignment;
  final Duration duration;

  const StaggeredColumn({
    super.key,
    required this.children,
    this.mainAxisSize = MainAxisSize.max,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.duration = AppMotion.enter,
  });

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: mainAxisSize,
        crossAxisAlignment: crossAxisAlignment,
        children: [
          for (var i = 0; i < children.length; i++)
            FadeSlideIn(
              index: i,
              duration: duration,
              child: children[i],
            ),
        ],
      );
}

/// Pull-to-refresh wrapper using the theme's primary colour for the indicator.
///
/// The [child] must be scrollable (e.g. a ListView/CustomScrollView) for the
/// gesture to work.
class PullToRefresh extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final double displacement;
  final Color? color;

  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.displacement = 48,
    this.color,
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        displacement: displacement,
        color: color ?? Theme.of(context).colorScheme.primary,
        child: child,
      );
}

/// Runs [action] and reports failures in a snackbar (with a retry action)
/// instead of letting a refresh failure surface as an unhandled error.
Future<void> runRefresh(
  BuildContext context,
  Future<void> Function() action, {
  String message = 'Could not refresh. Please try again.',
}) async {
  try {
    await action();
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () => runRefresh(context, action, message: message),
        ),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context,
    {required String title,
    required String message,
    String action = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return r ?? false;
}

/// Small stat block used inside hero cards (white text).
class HeroStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  const HeroStat(
      {super.key,
      required this.icon,
      required this.label,
      required this.value});

  @override
  Widget build(BuildContext context) {
    final onPrimary = AppColors.onHero(context);
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: onPrimary.withValues(alpha: 0.18),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: onPrimary),
      ),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: onPrimary.withValues(alpha: 0.8),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              ksh(value),
              style: TextStyle(
                fontFamily: AppColors.numberFont(context),
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: onPrimary,
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Fades a chart in while it rises slightly, once, when first shown. Reduced
/// motion shows it immediately.
class ChartEntrance extends StatelessWidget {
  const ChartEntrance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.slow,
      curve: AppMotion.easeOut,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}
