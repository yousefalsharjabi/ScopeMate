import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _introController;
  late final AnimationController _orbitController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;
  late final Animation<double> _creditFade;
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _logoScale = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
      ),
    );

    _logoFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );

    _textFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.35, 0.8, curve: Curves.easeOut),
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.35, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    _creditFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.55, 1.0, curve: Curves.easeOut),
    );

    _introController.forward();
    _timer = Timer(const Duration(milliseconds: 2800), _goHome);
  }

  void _goHome() {
    if (_navigated || !mounted) return;
    _navigated = true;
    _timer?.cancel();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _introController.dispose();
    _orbitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFF1B1547),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goHome,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                Color(0xFF4A3F9F),
                Color(0xFF2E2670),
                Color(0xFF1B1547),
              ],
              stops: [0.0, 0.52, 1.0],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Subtle H&E stained microscopy background pattern
              AnimatedBuilder(
                animation: _orbitController,
                builder: (_, __) => CustomPaint(
                  painter: _MicroscopyBackdropPainter(
                    progress: _orbitController.value,
                  ),
                ),
              ),

              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    children: [
                      const Spacer(flex: 3),

                      // Optical eyepiece emblem + App icon
                      FadeTransition(
                        opacity: _logoFade,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: SizedBox(
                            width: 196,
                            height: 196,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                // Soft eosin & hematoxylin outer glow
                                Container(
                                  width: 186,
                                  height: 186,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: RadialGradient(
                                      colors: [
                                        AppColors.eosin.withValues(alpha: 0.34),
                                        AppColors.hematoxylin
                                            .withValues(alpha: 0.14),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),

                                // Rotating optical microscope reticle ring
                                AnimatedBuilder(
                                  animation: _orbitController,
                                  builder: (_, __) => Transform.rotate(
                                    angle: _orbitController.value * 2 * math.pi,
                                    child: CustomPaint(
                                      size: const Size(168, 168),
                                      painter: _OpticalRingPainter(),
                                    ),
                                  ),
                                ),

                                // Main circular lens container with app icon
                                Container(
                                  width: 132,
                                  height: 132,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: [
                                        Color(0xFFFF9DB9),
                                        AppColors.eosin,
                                        Color(0xFF7B6FE0),
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.35),
                                        blurRadius: 24,
                                        offset: const Offset(0, 10),
                                      ),
                                    ],
                                  ),
                                  child: ClipOval(
                                    child: Image.asset(
                                      'assets/images/app_icon.png',
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        color: AppColors.hematoxylinDark,
                                        child: const Icon(
                                          Icons.biotech,
                                          size: 62,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 28),

                      // App Name & Tagline
                      FadeTransition(
                        opacity: _textFade,
                        child: SlideTransition(
                          position: _textSlide,
                          child: Column(
                            children: [
                              Text(
                                'شرائحي المجهرية',
                                textAlign: TextAlign.center,
                                style: textTheme.headlineMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'مكتبتك الذكية لتصوير الشرائح وتنظيمها ومراجعتها',
                                textAlign: TextAlign.center,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(30),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.16),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.biotech,
                                      size: 16,
                                      color: Color(0xFFFF9DB9),
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'تصوير  •  تصنيف  •  ذاكرة ذكية',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const Spacer(flex: 3),

                      // Developer footer credit
                      FadeTransition(
                        opacity: _creditFade,
                        child: Column(
                          children: [
                            // Subtle progress accent bar
                            SizedBox(
                              width: 110,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  minHeight: 3,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.14),
                                  valueColor: const AlwaysStoppedAnimation(
                                    Color(0xFFFF8EB0),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.18),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.code_rounded,
                                        size: 16,
                                        color: Color(0xFFFF9DB9),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'تطوير يوسف الشرجبي',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.phone_outlined,
                                        size: 14,
                                        color:
                                            Colors.white.withValues(alpha: 0.8),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '773095002',
                                        textDirection: TextDirection.ltr,
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.9),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _MicroscopyBackdropPainter extends CustomPainter {
  const _MicroscopyBackdropPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.42);

    // Ambient H&E stained bokeh glows
    final eosinGlow = Paint()
      ..color = AppColors.eosin.withValues(alpha: 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 70);
    canvas.drawCircle(
      Offset(size.width * 0.16, size.height * 0.18),
      110,
      eosinGlow,
    );
    canvas.drawCircle(
      Offset(size.width * 0.86, size.height * 0.78),
      125,
      eosinGlow,
    );

    // Subtle concentric optical microscope grid rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.055);
    for (final r in [120.0, 185.0, 255.0, 330.0]) {
      canvas.drawCircle(center, r, ringPaint);
    }

    // Floating abstract stained cells (nuclei + cytoplasm)
    final cells = <(double, double, double, bool)>[
      (0.14, 0.28, 16, true),
      (0.84, 0.22, 22, false),
      (0.18, 0.68, 20, false),
      (0.82, 0.62, 14, true),
      (0.75, 0.14, 10, true),
      (0.28, 0.84, 12, true),
    ];

    for (var i = 0; i < cells.length; i++) {
      final (rx, ry, radius, isPink) = cells[i];
      final drift = math.sin((progress * 2 * math.pi) + i * 1.1) * 6;
      final pos = Offset(size.width * rx, size.height * ry + drift);

      final outer = Paint()
        ..color = (isPink ? AppColors.eosin : const Color(0xFF9F92FF))
            .withValues(alpha: 0.11);
      final nucleus = Paint()
        ..color = (isPink ? const Color(0xFFFFA8C3) : Colors.white)
            .withValues(alpha: 0.16);

      canvas.drawCircle(pos, radius, outer);
      canvas.drawCircle(pos + Offset(radius * 0.15, -radius * 0.1),
          radius * 0.36, nucleus);
    }
  }

  @override
  bool shouldRepaint(_MicroscopyBackdropPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _OpticalRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.32);

    // Two opposing optical calibration arcs
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 4,
      math.pi * 0.65,
      false,
      arcPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi * 0.75,
      math.pi * 0.65,
      false,
      arcPaint..color = const Color(0xFFFF8EB0).withValues(alpha: 0.6),
    );

    // Fine measurement tick marks around the optical ring
    final tickPaint = Paint()
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.25);
    for (var i = 0; i < 24; i++) {
      final angle = (i / 24) * 2 * math.pi;
      final inner = radius - (i % 6 == 0 ? 7 : 4);
      final p1 = Offset(
        center.dx + math.cos(angle) * inner,
        center.dy + math.sin(angle) * inner,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawLine(p1, p2, tickPaint);
    }
  }

  @override
  bool shouldRepaint(_OpticalRingPainter oldDelegate) => false;
}
