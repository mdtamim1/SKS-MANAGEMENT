import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/sks_tokens.dart';

/// Tactile 3D executive card with perspective tilt (max 8 deg) and tap-to-flip.
/// Isolated with [RepaintBoundary] and respects reduce-motion accessibility.
class Tactile3dCard extends StatefulWidget {
  const Tactile3dCard({
    super.key,
    required this.front,
    this.back,
    this.onTap,
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = SksSpacing.radiusMd,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget front;
  final Widget? back;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  State<Tactile3dCard> createState() => _Tactile3dCardState();
}

class _Tactile3dCardState extends State<Tactile3dCard>
    with SingleTickerProviderStateMixin {
  static const double _maxTiltRadians = 8 * math.pi / 180; // Strictly <= 8 deg
  double _rotX = 0;
  double _rotY = 0;
  bool _flipped = false;

  void _updateTilt(Offset localPosition, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final nx = ((localPosition.dx / size.width) * 2 - 1).clamp(-1.0, 1.0);
    final ny = ((localPosition.dy / size.height) * 2 - 1).clamp(-1.0, 1.0);
    setState(() {
      _rotY = nx * _maxTiltRadians;
      _rotX = -ny * _maxTiltRadians;
    });
  }

  void _resetTilt() {
    if (_rotX == 0 && _rotY == 0) return;
    setState(() {
      _rotX = 0;
      _rotY = 0;
    });
  }

  void _handleTap() {
    if (widget.back != null) {
      setState(() => _flipped = !_flipped);
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = widget.backgroundColor ??
        (isDark ? SksColors.surfaceDark : SksColors.surface);
    final border = widget.borderColor ??
        (isDark ? SksColors.borderDark : SksColors.border);

    Widget content = Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: border, width: 1),
      ),
      child: _flipped && widget.back != null ? widget.back : widget.front,
    );

    if (reduceMotion) {
      return RepaintBoundary(
        child: GestureDetector(onTap: _handleTap, child: content),
      );
    }

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return MouseRegion(
            onHover: (event) => _updateTilt(
              event.localPosition,
              Size(constraints.maxWidth, constraints.maxHeight > 0 ? constraints.maxHeight : 140),
            ),
            onExit: (_) => _resetTilt(),
            child: GestureDetector(
              onPanUpdate: (details) => _updateTilt(
                details.localPosition,
                Size(constraints.maxWidth, constraints.maxHeight > 0 ? constraints.maxHeight : 140),
              ),
              onPanEnd: (_) => _resetTilt(),
              onPanCancel: _resetTilt,
              onTap: _handleTap,
              child: TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                tween: Tween<double>(begin: 0, end: _flipped ? math.pi : 0),
                builder: (context, flipAngle, _) {
                  final showBack = flipAngle > math.pi / 2 && widget.back != null;
                  final matrix = Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateX(_rotX)
                    ..rotateY(_rotY + flipAngle);

                  return Transform(
                    alignment: Alignment.center,
                    transform: matrix,
                    child: Container(
                      padding: widget.padding,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(widget.borderRadius),
                        border: Border.all(color: border, width: 1),
                      ),
                      child: showBack
                          ? Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()..rotateY(math.pi),
                              child: widget.back,
                            )
                          : widget.front,
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
