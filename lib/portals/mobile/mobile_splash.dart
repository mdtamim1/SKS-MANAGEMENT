import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/sks_tokens.dart';
import '../../shared/widgets/sks_logo.dart';

/// Android-only animated premium splash (logo reveal + brass pulse ring).
class MobileSplashScreen extends StatefulWidget {
  const MobileSplashScreen({super.key});

  @override
  State<MobileSplashScreen> createState() => _MobileSplashScreenState();
}

class _MobileSplashScreenState extends State<MobileSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..repeat();

  @override
  void dispose() {
    _intro.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Animation<double> _interval(double begin, double end, Curve curve) =>
      CurvedAnimation(
        parent: _intro,
        curve: Interval(begin, end, curve: curve),
      );

  @override
  Widget build(BuildContext context) {
    final logoAnim = _interval(0.0, 0.6, Curves.easeOutBack);
    final textAnim = _interval(0.35, 0.85, Curves.easeOutCubic);
    final barAnim = _interval(0.6, 1.0, Curves.easeOut);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: SksColors.charcoalInk,
      ),
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0B1320), Color(0xFF13284A), Color(0xFF0B1320)],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 170,
                  height: 170,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, _) {
                          final v = _pulse.value;
                          return Container(
                            width: 96 + 70 * v,
                            height: 96 + 70 * v,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: SksColors.brassDark
                                    .withValues(alpha: (1 - v) * 0.55),
                                width: 1.6,
                              ),
                            ),
                          );
                        },
                      ),
                      FadeTransition(
                        opacity: _interval(0.0, 0.4, Curves.easeOut),
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.55, end: 1.0)
                              .animate(logoAnim),
                          child: Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: const Color(0x14FFFFFF),
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(
                                color: SksColors.brassDark
                                    .withValues(alpha: 0.55),
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x40C29F59),
                                  blurRadius: 30,
                                ),
                              ],
                            ),
                            child: const SksLogo(
                              size: 56,
                              variant: SksLogoVariant.reversed,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FadeTransition(
                  opacity: textAnim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.5),
                      end: Offset.zero,
                    ).animate(textAnim),
                    child: const Column(
                      children: [
                        Text(
                          'SKS MANAGEMENT',
                          style: TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.2,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'BUSINESS LEDGER',
                          style: TextStyle(
                            color: SksColors.brassDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 3.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                FadeTransition(
                  opacity: barAnim,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: const SizedBox(
                      width: 120,
                      child: LinearProgressIndicator(
                        minHeight: 3,
                        color: SksColors.brassDark,
                        backgroundColor: Color(0x1AFFFFFF),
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
  }
}
