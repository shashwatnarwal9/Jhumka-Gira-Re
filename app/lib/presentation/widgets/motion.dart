import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jhumka_gira_re/presentation/theme.dart';

// Motion from the Stitch design (docs/DECISIONS.md #107). Every animation here is
// finite or tied to a state that ends: a repeating one would keep
// `pumpAndSettle` and the battery busy forever. All of them are skipped when
// the system asks for reduced motion.

const _jhumka = AssetImage('assets/images/jhumka.png');

/// Launch "Jhumka Wipe": the rose curtain holds for 450 ms (Android 12+
/// fades its own splash out over the first frames), then the jhumka swings
/// across and wipes it away (700 ms), revealing [child]. Taps go through to
/// [child] meanwhile.
class JhumkaWipe extends StatefulWidget {
  const JhumkaWipe({required this.child, super.key});

  final Widget child;

  @override
  State<JhumkaWipe> createState() => _JhumkaWipeState();
}

class _JhumkaWipeState extends State<JhumkaWipe>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450 + 700),
  );
  static const _wipe = Interval(450 / 1150, 1);
  var _done = false;

  @override
  void initState() {
    super.initState();
    // From the frame after the first one: a cold start's first frame can
    // take longer than the whole wipe, which would then never be seen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _c.forward().whenComplete(() {
        if (mounted) setState(() => _done = true);
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_done) unawaited(precacheImage(_jhumka, context));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done || Motion.reduced(context)) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final p = _wipe.transform(_c.value);
                final t = Motion.enter.transform(p);
                final width = MediaQuery.sizeOf(context).width;
                // A damped pendulum: big swing first, settling as it exits.
                final swing = math.sin(p * math.pi * 3) * 0.6 * (1 - t);
                return Stack(
                  children: [
                    Transform.translate(
                      offset: Offset(t * width * 1.1, 0),
                      child: const ColoredBox(
                        color: AppColors.primary,
                        child: Center(
                          child: Text(
                            'Jhumka Gira Re',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontWeight: FontWeight.w800,
                              fontSize: 24,
                              color: Colors.white,
                              // Above the Navigator: no Material sets this.
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: width / 2 - 56 + t * width * 0.9,
                      top: MediaQuery.sizeOf(context).height / 2 - 140,
                      child: Transform.rotate(
                        angle: swing,
                        alignment: Alignment.topCenter,
                        child: const Image(
                          image: _jhumka,
                          width: 112,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Pendulum sway around the top centre, ±8° damping to rest over 1.8 s.
/// Plays on first build and again each time [trigger] changes.
class Sway extends StatefulWidget {
  const Sway({required this.child, this.trigger = 0, super.key});

  final Widget child;
  final int trigger;

  @override
  State<Sway> createState() => _SwayState();
}

class _SwayState extends State<Sway> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void didUpdateWidget(Sway old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => Transform.rotate(
        angle:
            math.sin(_c.value * math.pi * 4) *
            (8 * math.pi / 180) *
            (1 - _c.value),
        alignment: Alignment.topCenter,
        child: child,
      ),
    );
  }
}

/// "Spotlight Pop": fades in while scaling 0.92 → 1.03 → 1 after [delay]
/// (used for staggered lists).
class PopIn extends StatefulWidget {
  const PopIn({required this.child, this.delay = Duration.zero, super.key});

  final Widget child;
  final Duration delay;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  static const _pop = Duration(milliseconds: 360);
  late final _c = AnimationController(
    vsync: this,
    duration: widget.delay + _pop,
  );
  late final _t = CurvedAnimation(
    parent: _c,
    curve: Interval(
      widget.delay.inMicroseconds / (widget.delay + _pop).inMicroseconds,
      1,
    ),
  );
  static final _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.92,
        end: 1.03,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 60,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1.03,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 40,
    ),
  ]);

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return FadeTransition(
      opacity: CurvedAnimation(parent: _t, curve: const Interval(0, 0.4)),
      child: ScaleTransition(scale: _scale.animate(_t), child: widget.child),
    );
  }
}

/// Slides [child] up from below its own height while fading in (260 ms,
/// decelerating): the departure check card.
class SlideUpIn extends StatelessWidget {
  const SlideUpIn({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Motion.reduced(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: 0),
          duration: Motion.surfaceEnter,
          curve: Motion.enter,
          child: child,
          builder: (context, v, child) => FractionalTranslation(
            translation: Offset(0, v),
            child: Opacity(opacity: 1 - v, child: child),
          ),
        );
}

/// A shimmer band sweeping across [child] while [active] (the photo while
/// the AI tags it). Stops when [active] turns false.
class Shimmer extends StatefulWidget {
  const Shimmer({required this.child, required this.active, super.key});

  final Widget child;
  final bool active;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Shimmer old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.active) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || Motion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final x = -1.5 + _c.value * 3;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            child!,
            Positioned.fill(
              child: IgnorePointer(
                child: FractionalTranslation(
                  translation: Offset(x, 0),
                  child: Transform.rotate(
                    angle: 0.3,
                    child: FractionallySizedBox(
                      widthFactor: 0.35,
                      heightFactor: 1.6,
                      child: ColoredBox(color: Colors.white.withAlpha(90)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A radar ring expanding and fading behind [child]; [cycles] rings, then it
/// rests. ponytail: bounded to 3 rings so tests settle and the battery is
/// spared; a ring per location fix is the upgrade if the pill gets the stream.
class RadarPulse extends StatefulWidget {
  const RadarPulse({
    required this.child,
    required this.active,
    this.color = AppColors.primary,
    this.cycles = 3,
    super.key,
  });

  final Widget child;
  final bool active;
  final Color color;
  final int cycles;

  @override
  State<RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<RadarPulse>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 1600 * widget.cycles),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.forward();
  }

  @override
  void didUpdateWidget(RadarPulse old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
    if (!widget.active) _c.reset();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final ring = (_c.value * widget.cycles) % 1;
        final on = _c.isAnimating;
        return CustomPaint(
          painter: on ? _RingPainter(ring, widget.color) : null,
          child: child,
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).inflate(t * 10),
      Radius.circular(size.height / 2 + t * 10),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withAlpha((180 * (1 - t)).round()),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t;
}

/// "Found it!": a burst of rose and coral sparkles from the screen centre,
/// drawn over everything for 900 ms.
void sparkleBurst(BuildContext context) {
  if (Motion.reduced(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(child: _Sparkles(onDone: entry.remove)),
  );
  overlay.insert(entry);
}

class _Sparkles extends StatefulWidget {
  const _Sparkles({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_Sparkles> createState() => _SparklesState();
}

class _SparklesState extends State<_Sparkles>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _SparklePainter(_c),
  );
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.t) : super(repaint: t);

  final Animation<double> t;
  static const _count = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final v = Curves.easeOutCubic.transform(t.value);
    final centre = size.center(Offset.zero);
    final paint = Paint();
    for (var i = 0; i < _count; i++) {
      final angle = i * 2 * math.pi / _count;
      final reach = (i.isEven ? 170.0 : 115.0) * v;
      paint.color = (i % 3 == 0 ? AppColors.coral : AppColors.primary)
          .withAlpha((255 * (1 - t.value)).round());
      final p = centre + Offset(math.cos(angle), math.sin(angle)) * reach;
      _star(canvas, p, (i.isEven ? 12.0 : 8.0) * (1 - v * 0.5), paint);
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var k = 0; k < 8; k++) {
      final rr = k.isEven ? r : r * 0.35;
      final a = k * math.pi / 4;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_SparklePainter old) => false;
}
