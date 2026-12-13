
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/eye_logo.dart';
import '../auth/login_screen.dart';
import '../shell/main_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {

  static const Duration _splashDuration =
  Duration(milliseconds: 3000);

  static const Duration _exitDuration =
  Duration(milliseconds: 200);

  late final AnimationController _exitController;
  late final AnimationController _eyePop;
  late final AnimationController _ring1;
  late final AnimationController _ring2;
  late final AnimationController _scan;
  late final AnimationController _titleAnim;
  late final AnimationController _taglineAnim;

  late final Animation<double> _eyeScale;
  late final Animation<double> _eyeAlpha;

  Timer? _goNextTimer;
  Timer? _ring2Timer;
  Timer? _titleTimer;
  Timer? _taglineTimer;

  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();

    // Exit transition
    _exitController = AnimationController(
      vsync: this,
      duration: _exitDuration,
    );

    // Eye entrance
    _eyePop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    _eyeScale = Tween<double>(
      begin: 0.3,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _eyePop,
        curve: Curves.easeOutBack,
      ),
    );

    _eyeAlpha = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _eyePop,
        curve: const Interval(0.0, 0.6),
      ),
    );

    // Pulse rings
    _ring1 = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _ring2 = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    // Continuous eye scanning
    _scan = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // Text animations
    _titleAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _taglineAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _startAnimations();
      }
    });
  }

  // START SPLASH ANIMATIONS
  void _startAnimations() {

    _eyePop.forward();

    _ring1.repeat();

    _ring2Timer = Timer(
      const Duration(milliseconds: 700),
          () {
        if (mounted && !_isNavigating) {
          _ring2.repeat();
        }
      },
    );

    _scan.repeat(reverse: true);

    _titleTimer = Timer(
      const Duration(milliseconds: 350),
          () {
        if (mounted && !_isNavigating) {
          _titleAnim.forward();
        }
      },
    );

    _taglineTimer = Timer(
      const Duration(milliseconds: 600),
          () {
        if (mounted && !_isNavigating) {
          _taglineAnim.forward();
        }
      },
    );

    _goNextTimer = Timer(
      _splashDuration,
      _fadeOutAndGoNext,
    );
  }

  // COORDINATED EXIT ANIMATION
  Future<void> _fadeOutAndGoNext() async {

    if (!mounted || _isNavigating) return;

    _isNavigating = true;

    // Cancel pending timers
    _ring2Timer?.cancel();
    _titleTimer?.cancel();
    _taglineTimer?.cancel();

    // IMPORTANT:
    // Do not stop scan or pulse animations here.
    // They must continue while the exit transition runs.

    // Animate background and splash content together
    await _exitController.forward();

    if (!mounted) return;

    // Stop animations only after the transition finishes
    _eyePop.stop();
    _ring1.stop();
    _ring2.stop();
    _scan.stop();
    _titleAnim.stop();
    _taglineAnim.stop();

    _openNextScreen();
  }

  // OPEN LOGIN OR HOME SCREEN
  void _openNextScreen() {

    if (!mounted) return;

    final loggedIn =
        FirebaseAuth.instance.currentUser != null;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,

        pageBuilder: (_, __, ___) {
          return loggedIn
              ? const MainShell()
              : const LoginScreen();
        },

        transitionsBuilder: (_, animation, __, child) {
          return child;
        },
      ),
    );
  }

  @override
  void dispose() {

    _goNextTimer?.cancel();
    _ring2Timer?.cancel();
    _titleTimer?.cancel();
    _taglineTimer?.cancel();

    _exitController.dispose();
    _eyePop.dispose();
    _ring1.dispose();
    _ring2.dispose();
    _scan.dispose();
    _titleAnim.dispose();
    _taglineAnim.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {

    return AnimatedBuilder(
      animation: _exitController,

      builder: (context, child) {

        final progress = Curves.easeInOutCubic.transform(
          _exitController.value,
        );

        // Teal gradually changes into the login background
        final backgroundColor = Color.lerp(
          AppColors.splash,
          AppColors.background,
          progress,
        )!;

        // Splash content fades and moves upward
        final contentOpacity = 1.0 -
            Curves.easeInCubic.transform(progress);

        final contentOffset = -30.0 * progress;

        return Scaffold(
          backgroundColor: backgroundColor,

          body: Opacity(
            opacity: contentOpacity,

            child: Transform.translate(
              offset: Offset(0, contentOffset),

              child: SizedBox.expand(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,

                  children: [

                    // EYE LOGO AND PULSE RINGS
                    SizedBox(
                      width: 200,
                      height: 200,

                      child: Stack(
                        alignment: Alignment.center,

                        children: [

                          _PulseRing(
                            controller: _ring1,
                          ),

                          _PulseRing(
                            controller: _ring2,
                          ),

                          // Eye with continuous scanning
                          AnimatedBuilder(
                            animation: Listenable.merge([
                              _eyePop,
                              _scan,
                            ]),

                            builder: (context, child) {

                              return Opacity(
                                opacity: _eyeAlpha.value,

                                child: Transform.scale(
                                  scale: _eyeScale.value,

                                  child: EyeLogo(
                                    width: 110,
                                    scan: _scan.value,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // APP TITLE
                    _buildAnimatedText(
                      'AccessVision',
                      _titleAnim,
                      38,
                      FontWeight.bold,
                    ),

                    const SizedBox(height: 6),

                    // TAGLINE
                    _buildAnimatedText(
                      'Stay alert. Stay safe.',
                      _taglineAnim,
                      17,
                      FontWeight.normal,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ANIMATED TEXT
  Widget _buildAnimatedText(
      String text,
      AnimationController controller,
      double fontSize,
      FontWeight fontWeight,
      ) {

    final slide = Tween<double>(
      begin: 18,
      end: 0,
    ).animate(
      CurvedAnimation(
        parent: controller,
        curve: Curves.easeOutCubic,
      ),
    );

    final opacity = CurvedAnimation(
      parent: controller,
      curve: Curves.easeOut,
    );

    return AnimatedBuilder(
      animation: controller,

      builder: (_, __) {

        return Opacity(
          opacity: opacity.value,

          child: Transform.translate(
            offset: Offset(0, slide.value),

            child: Text(
              text,

              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: fontWeight,
              ),
            ),
          ),
        );
      },
    );
  }
}


// PULSE RING
class _PulseRing extends StatelessWidget {

  final AnimationController controller;

  const _PulseRing({
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {

    final scale = Tween<double>(
      begin: 0.6,
      end: 1.5,
    ).animate(
      CurvedAnimation(
        parent: controller,
        curve: Curves.easeOutCubic,
      ),
    );

    final alpha = Tween<double>(
      begin: 0.65,
      end: 0.0,
    ).animate(
      CurvedAnimation(
        parent: controller,
        curve: Curves.easeIn,
      ),
    );

    return AnimatedBuilder(
      animation: controller,

      builder: (_, __) {

        return Opacity(
          opacity: alpha.value,

          child: Transform.scale(
            scale: scale.value,

            child: Container(
              width: 150,
              height: 150,

              decoration: BoxDecoration(
                shape: BoxShape.circle,

                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.7),
                  width: 2.0,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
