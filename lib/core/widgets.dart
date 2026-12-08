import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'format.dart';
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
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 550));
  late final Animation<double> _a =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(Duration(milliseconds: 70 * math.min(widget.index, 8)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _a,
        child: SlideTransition(
          position:
              Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(_a),
          child: widget.child,
        ),
      );
}

/// Counts up to [value] and animates smoothly whenever it changes.
class AnimatedMoney extends StatelessWidget {
  final double value;
  final TextStyle? style;
  final String prefix;
  const AnimatedMoney(
      {super.key, required this.value, this.style, this.prefix = 'KSh '});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text('$prefix${money(v)}', style: style),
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
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: color ?? cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child:
          InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Gradient card with decorative shapes. Children should use white text.
class HeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const HeroCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: AppColors.hero(context),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: AppColors.brand.withValues(alpha: 0.28),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: CustomPaint(
            painter: HeroPainter(),
            child: Padding(
              padding: padding,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: IconTheme.merge(
                    data: const IconThemeData(color: Colors.white),
                    child: child),
              ),
            ),
          ),
        ),
      );
}

class HeroPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.08);
    canvas.drawCircle(
        Offset(s.width * 0.92, s.height * 0.05), s.shortestSide * 0.55, p);
    canvas.drawCircle(
        Offset(s.width * 1.02, s.height * 0.95), s.shortestSide * 0.38, p);
    canvas.drawCircle(
        Offset(s.width * 0.05, s.height * 1.05),
        s.shortestSide * 0.32,
        Paint()..color = Colors.white.withValues(alpha: 0.05));
    final wave = Path()
      ..moveTo(0, s.height * 0.78)
      ..quadraticBezierTo(
          s.width * 0.3, s.height * 0.62, s.width * 0.55, s.height * 0.8)
      ..quadraticBezierTo(
          s.width * 0.8, s.height * 0.98, s.width, s.height * 0.76)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(
        wave, Paint()..color = Colors.white.withValues(alpha: 0.05));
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

/// Illustrated empty state.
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
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: SizedBox(
            width: 128,
            height: 128,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withValues(alpha: 0.08))),
              Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withValues(alpha: 0.14))),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.hero(context),
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.brand.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6)),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 30),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        Text(title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant)),
        if (actionLabel != null) ...[
          const SizedBox(height: 20),
          FilledButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ]),
    );
  }
}

/// Rounded progress bar that animates to [value] (0..1).
class AnimatedBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  final Color? track;
  const AnimatedBar(
      {super.key,
      required this.value,
      required this.color,
      this.height = 8,
      this.track});

  @override
  Widget build(BuildContext context) {
    final bg = track ?? Theme.of(context).colorScheme.surfaceContainerHighest;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Stack(children: [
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
      ),
    );
  }
}

/// Circular progress ring with a centre widget.
class RingGauge extends StatelessWidget {
  final double value; // 0..1 (clamped)
  final Color color;
  final Color? track;
  final double size;
  final double stroke;
  final Widget? child;
  const RingGauge({
    super.key,
    required this.value,
    required this.color,
    this.track,
    this.size = 96,
    this.stroke = 10,
    this.child,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 1000),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => CustomPaint(
            painter: _RingPainter(
                v,
                color,
                track ?? Theme.of(context).colorScheme.surfaceContainerHighest,
                stroke),
            child: Center(child: child),
          ),
        ),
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
  Widget build(BuildContext context) => Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle),
          child: Icon(icon, size: 16),
        ),
        const SizedBox(width: 8),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(
                    fontSize: 11, color: Colors.white.withValues(alpha: 0.8))),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(ksh(value),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14)),
            ),
          ]),
        ),
      ]);
}
