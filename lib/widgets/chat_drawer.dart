import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../screens/max_shell.dart';
import '../services/auth_service.dart';

/// Sidebar of the web chat (`#sidebar`, 280px): brand, New chat, search,
/// Tools / School, "Your chats", Settings and the account card.
class ChatDrawer extends StatelessWidget {
  const ChatDrawer({
    super.key,
    required this.user,
    this.signedIn = true,
    required this.conversations,
    required this.currentConversationId,
    required this.searchController,
    required this.searchQuery,
    required this.betaFeatures,
    required this.canExport,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onNewChat,
    required this.onExportConversation,
    required this.onSelectConversation,
    required this.onRenameConversation,
    required this.onDeleteConversation,
    required this.onOpenWorkspace,
    required this.onOpenSettings,
    this.onSignIn,
    required this.onSignOut,
  });

  final MaxUser? user;
  final bool signedIn;
  final List<Map<String, dynamic>> conversations;
  final String? currentConversationId;
  final TextEditingController searchController;
  final String searchQuery;
  final bool betaFeatures;
  final bool canExport;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onNewChat;
  final VoidCallback onExportConversation;
  final ValueChanged<String> onSelectConversation;
  final ValueChanged<Map<String, dynamic>> onRenameConversation;
  final ValueChanged<Map<String, dynamic>> onDeleteConversation;
  final ValueChanged<String> onOpenWorkspace;
  final VoidCallback onOpenSettings;
  final VoidCallback? onSignIn;
  final Future<void> Function() onSignOut;

  static const _muted = Color(0xFF737373);

  @override
  Widget build(BuildContext context) {
    final filtered = conversations.where((item) {
      final title = (item['title'] ?? 'New chat').toString().toLowerCase();
      return title.contains(searchQuery);
    }).toList();

    return Drawer(
      width: 280,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Brand
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset('assets/max-ai-icon.png', width: 28, height: 28),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'MAX AI',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            // New chat
            _row(
              context,
              label: 'New chat',
              leading: const Icon(Icons.add, size: 22, color: Color(0xFFF5F5F5)),
              onTap: onNewChat,
              trailing: canExport
                  ? IconButton(
                      tooltip: 'Share chat',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.more_horiz, size: 18, color: _muted),
                      onPressed: () {
                        Navigator.pop(context);
                        onExportConversation();
                      },
                    )
                  : null,
            ),
            // Search
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: TextField(
                controller: searchController,
                onChanged: onSearchChanged,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search chats',
                  hintStyle: const TextStyle(color: Color(0xFF858585), fontSize: 14),
                  prefixIcon: const Icon(Icons.search, size: 19, color: Color(0xFF858585)),
                  suffixIcon: searchQuery.isEmpty
                      ? null
                      : IconButton(
                          onPressed: onClearSearch,
                          icon: const Icon(Icons.close, size: 17),
                        ),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0x12FFFFFF),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            _row(
              context,
              label: 'Tools',
              leading: SvgPicture.asset('assets/icons/tools-icon.svg', width: 20, height: 20),
              onTap: () => onOpenWorkspace('tools'),
            ),
            if (signedIn && user?.schoolAccess == true) ...[
              _row(
                context,
                label: 'School',
                leading: const Icon(Icons.school_outlined, size: 21, color: Color(0xFFF5F5F5)),
                onTap: () => MaxNav.tab.value = MaxTab.school,
              ),
              _row(
                context,
                label: 'MAX Home',
                leading: const Icon(Icons.home_outlined, size: 21, color: Color(0xFFF5F5F5)),
                onTap: () => onOpenWorkspace('home'),
              ),
              _row(
                context,
                label: 'Memory',
                leading: const Icon(Icons.memory_outlined, size: 21, color: Color(0xFFF5F5F5)),
                onTap: () => onOpenWorkspace('memory'),
              ),
              _row(
                context,
                label: 'Images',
                leading: const Icon(Icons.image_outlined, size: 21, color: Color(0xFFF5F5F5)),
                onTap: () => onOpenWorkspace('images'),
              ),
              if (user?.betaTesterApproved == true && betaFeatures)
                _row(
                  context,
                  label: 'Beta Tester Tools',
                  leading: const Icon(Icons.science_outlined, size: 21, color: Color(0xFFF5F5F5)),
                  onTap: () => onOpenWorkspace('beta-tools'),
                ),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(
                'Your chats',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted),
              ),
            ),
            Expanded(
              child: !signedIn
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(22, 6, 22, 0),
                      child: Text(
                        'Guest chats are temporary. Sign up to save your conversations.',
                        style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 13.5, height: 1.45),
                      ),
                    )
                  : filtered.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.fromLTRB(22, 6, 22, 0),
                          child: Text(
                            'No conversations found',
                            style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 13),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            final id = (item['id'] ?? '').toString();
                            final selected = id == currentConversationId;
                            return Material(
                              color: selected ? const Color(0xFF141414) : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () {
                                  Navigator.pop(context);
                                  onSelectConversation(id);
                                },
                                child: SizedBox(
                                  height: 40,
                                  child: Row(
                                    children: [
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          (item['title'] ?? 'New chat').toString(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        padding: EdgeInsets.zero,
                                        iconSize: 18,
                                        color: const Color(0xFF141414),
                                        icon: const Icon(Icons.more_horiz, size: 18, color: _muted),
                                        onSelected: (action) {
                                          if (action == 'rename') onRenameConversation(item);
                                          if (action == 'delete') onDeleteConversation(item);
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'rename', child: Text('Rename')),
                                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            const Divider(height: 1, color: Color(0xFF1F1F1F), indent: 8, endIndent: 8),
            _row(
              context,
              label: 'Settings',
              leading: SvgPicture.asset(
                'assets/icons/settings.svg',
                width: 20,
                height: 20,
                colorFilter: const ColorFilter.mode(Color(0xFFF5F5F5), BlendMode.srcIn),
              ),
              onTap: onOpenSettings,
            ),
            // Account card
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Navigator.pop(context);
                  if (!signedIn) onSignIn?.call();
                },
                child: SizedBox(
                  height: 54,
                  child: Row(
                    children: [
                      const SizedBox(width: 6),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFF3F5F8),
                        ),
                        child: ClipOval(
                          child: signedIn && (user?.picture ?? '').isNotEmpty
                              ? Image.network(
                                  user!.picture!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      Image.asset('assets/max-ai-icon.png', fit: BoxFit.cover),
                                )
                              : Image.asset('assets/max-ai-icon.png', fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              signedIn ? (user?.name ?? 'MAX Account') : 'Sign in to MAX',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              signedIn ? (user?.email ?? '') : 'Continue with MAX Auth',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Color(0xFFA3A3A3)),
                            ),
                          ],
                        ),
                      ),
                      if (signedIn)
                        PopupMenuButton<String>(
                          color: const Color(0xFF141414),
                          icon: const Icon(Icons.more_horiz, size: 18, color: _muted),
                          onSelected: (value) {
                            if (value == 'signout') {
                              Navigator.pop(context);
                              onSignOut();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'signout', child: Text('Sign out')),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String label,
    required Widget leading,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          Navigator.pop(context);
          onTap();
        },
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              const SizedBox(width: 10),
              SizedBox(width: 24, child: Center(child: leading)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      ),
    );
  }
}
