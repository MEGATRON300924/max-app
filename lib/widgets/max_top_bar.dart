import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'max_orb.dart';

/// Top bar of the web chat (`.topbar`, 58px): sidebar toggle, centered
/// "MAX AI" with the small orb, Upgrade, share and the account avatar.
class MaxTopBar extends StatelessWidget {
  const MaxTopBar({
    super.key,
    required this.onMenu,
    required this.onUpgrade,
    required this.onShare,
    required this.onProfile,
    this.canShare = true,
    this.avatarUrl,
    this.title = 'MAX AI',
  });

  final String title;

  final VoidCallback onMenu;
  final VoidCallback onUpgrade;
  final VoidCallback onShare;
  final VoidCallback onProfile;
  final bool canShare;
  final String? avatarUrl;

  static const _toggleIcon =
      '<svg viewBox="0 0 24 24" fill="none" stroke="#aeb7d0" stroke-width="1.8"><rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M9 4v16" stroke-linecap="round"/><path d="m6.2 10 1.5 2-1.5 2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  static const _shareIcon =
      '<svg viewBox="0 0 24 24" fill="none" stroke="#aeb7d0" stroke-width="1.9"><path d="M12 16V4m0 0L7.5 8.5M12 4l4.5 4.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M5 13v5a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-5" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(bottom: BorderSide(color: Color(0xFF242424))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Brand stays centered on the screen like `.max-centered-brand`.
          IgnorePointer(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MaxOrb(size: 21),
                const SizedBox(width: 9),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF5F7FF),
                    letterSpacing: -.1,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _IconTap(
                tooltip: 'Show sidebar',
                onTap: onMenu,
                child: SvgPicture.string(_toggleIcon, width: 22, height: 22),
              ),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onUpgrade,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 9, vertical: 12),
                  child: Text(
                    'Upgrade',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF5F5F5),
                    ),
                  ),
                ),
              ),
              _IconTap(
                tooltip: 'Share chat',
                onTap: canShare ? onShare : null,
                child: Opacity(
                  opacity: canShare ? 1 : .4,
                  child: SvgPicture.string(_shareIcon, width: 22, height: 22),
                ),
              ),
              const SizedBox(width: 2),
              GestureDetector(
                onTap: onProfile,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFF3F5F8),
                    border: Border.all(color: const Color(0xFF292929)),
                  ),
                  child: ClipOval(
                    child: avatarUrl != null && avatarUrl!.isNotEmpty
                        ? Image.network(
                            avatarUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                Image.asset('assets/favicon2.png', fit: BoxFit.cover),
                          )
                        : Image.asset('assets/favicon2.png', fit: BoxFit.cover),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconTap extends StatelessWidget {
  const _IconTap({required this.child, required this.onTap, required this.tooltip});

  final Widget child;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: SizedBox(width: 40, height: 40, child: Center(child: child)),
      ),
    );
  }
}
