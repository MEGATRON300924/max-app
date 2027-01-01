import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// MAX Code destination control for the signed-in product navigation bar.
///
/// Visibility and entitlement checks belong to the parent navigation layer;
/// this widget only renders the official MAX Code identity and selected state.
class MaxCodeTabButton extends StatelessWidget {
  const MaxCodeTabButton({
    super.key,
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? const Color(0xFFF4F7FF) : const Color(0xFF9CA3AF);
    return Semantics(
      button: true,
      selected: selected,
      label: 'MAX Code',
      child: Material(
        color: selected ? const Color(0xFF202B43) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minWidth: 76, minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? const Color(0xFF3B82F6).withOpacity(.42)
                    : Colors.transparent,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SvgPicture.asset(
                  'assets/max-code-icon.svg',
                  width: 25,
                  height: 25,
                  semanticsLabel: 'MAX Code',
                ),
                const SizedBox(height: 4),
                Text(
                  'MAX Code',
                  style: TextStyle(
                    color: foreground,
                    fontSize: 10.5,
                    height: 1,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -.1,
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
