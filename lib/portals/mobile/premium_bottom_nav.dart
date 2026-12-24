import 'package:material_ui/material_ui.dart';

import '../../core/theme/sks_tokens.dart';

/// One tab in the Android-only [PremiumBottomNav].
class PremiumNavItem {
  const PremiumNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge = 0,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
}

/// Floating premium bottom navigation bar with an animated active pill,
/// badge counters and a raised brass "+" quick-action button in the centre.
///
/// Exactly 4 [items] are expected: two on each side of the centre button.
class PremiumBottomNav extends StatelessWidget {
  const PremiumBottomNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.onCenterTap,
    this.centerOpen = false,
    this.showCenterAction = true,
  }) : assert(items.length == 4);

  final List<PremiumNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCenterTap;
  final bool centerOpen;
  final bool showCenterAction;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);

    Widget tab(int i) => Expanded(
          child: _NavButton(
            item: items[i],
            selected: selectedIndex == i,
            onTap: () => onSelect(i),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: p.border.withValues(alpha: 0.7), width: 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: p.isDark ? const Color(0x66000000) : const Color(0x1F0F1B2D),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Row(
            children: [
              tab(0),
              tab(1),
              if (showCenterAction)
                SizedBox(
                  width: 78,
                  child: Center(
                    child: _CenterActionButton(
                      open: centerOpen,
                      onTap: onCenterTap,
                    ),
                  ),
                ),
              tab(2),
              tab(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final PremiumNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final iconColor = selected ? p.brass : p.textMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: selected ? 18 : 10,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? p.brass.withValues(alpha: p.isDark ? 0.20 : 0.14)
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.08 : 1.0,
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutBack,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: Icon(
                        selected ? item.activeIcon : item.icon,
                        key: ValueKey<bool>(selected),
                        size: 22,
                        color: iconColor,
                      ),
                    ),
                  ),
                  if (item.badge > 0)
                    Positioned(
                      top: -5,
                      right: -9,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 17),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.negative,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.surface, width: 1.5),
                        ),
                        child: Text(
                          item.badge > 99 ? '99+' : '${item.badge}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 240),
              style: TextStyle(
                fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? p.textPrimary : p.textMuted,
              ),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterActionButton extends StatefulWidget {
  const _CenterActionButton({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  State<_CenterActionButton> createState() => _CenterActionButtonState();
}

class _CenterActionButtonState extends State<_CenterActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Quick Add',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.9 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFE2C27E), Color(0xFF9A7B3F)],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x739A7B3F),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: AnimatedRotation(
              turns: widget.open ? 0.125 : 0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              child: const Icon(
                Icons.add_rounded,
                size: 30,
                color: SksColors.inkNavy,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
