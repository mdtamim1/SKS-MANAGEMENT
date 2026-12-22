import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum SksLogoVariant { color, mono, reversed }

class SksLogo extends StatelessWidget {
  const SksLogo({
    super.key,
    this.size = 36,
    this.variant = SksLogoVariant.color,
  });

  final double size;
  final SksLogoVariant variant;

  String get _assetPath => switch (variant) {
    SksLogoVariant.color => 'assets/brand/logo-color.svg',
    SksLogoVariant.mono => 'assets/brand/logo-mono.svg',
    SksLogoVariant.reversed => 'assets/brand/logo-reversed.svg',
  };

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      _assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticsLabel: 'SKS MANAGEMENT Logo',
    );
  }
}
