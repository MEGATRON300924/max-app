import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../screens/settings_screen.dart';

class ChatDrawer extends StatelessWidget {
  const ChatDrawer({
    super.key,
    required this.user,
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
    required this.onSignOut,
  });

  final MaxUser? user;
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
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final filtered = conversations.where((item) {
      final title = (item['title'] ?? 'New chat').toString().toLowerCase();
      return title.contains(searchQuery);
    }).toList();

    return Drawer(
      backgroundColor: const Color(0xFF101014),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFF2563EB),
                    child: Icon(Icons.auto_awesome),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'MAX AI',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          user?.name ?? 'MAX Account',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: Color(0xFF29292F)),
            _nav(context, Icons.add, 'New chat', onNewChat),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'YOUR CHATS',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.2,
                        color: Colors.white38,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Export current conversation',
                    visualDensity: VisualDensity.compact,
                    onPressed: canExport ? onExportConversation : null,
                    icon: const Icon(Icons.ios_share, size: 17),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: searchController,
                onChanged: onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Search conversations',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: searchQuery.isEmpty
                      ? null
                      : IconButton(
                          onPressed: onClearSearch,
                          icon: const Icon(Icons.close, size: 17),
                        ),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFF1A1A20),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No conversations found',
                        style: TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 6),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final id = (item['id'] ?? '').toString();
                        return ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.chat_bubble_outline,
                            size: 18,
                            color: Colors.white54,
                          ),
                          title: Text(
                            (item['title'] ?? 'New chat').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          selected: id == currentConversationId,
                          onTap: () {
                            Navigator.pop(context);
                            onSelectConversation(id);
                          },
                          trailing: PopupMenuButton<String>(
                            icon: const Icon(Icons.more_horiz, size: 18),
                            onSelected: (action) {
                              if (action == 'rename') {
                                onRenameConversation(item);
                              }
                              if (action == 'delete') {
                                onDeleteConversation(item);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Rename'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Text(
                'WORKSPACE',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  color: Colors.white38,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _nav(
              context,
              Icons.extension_outlined,
              'Tools & Connectors',
              () => onOpenWorkspace('tools'),
            ),
            _nav(
              context,
              Icons.home_outlined,
              'MAX Home',
              () => onOpenWorkspace('home'),
            ),
            _nav(
              context,
              Icons.memory_outlined,
              'Memory',
              () => onOpenWorkspace('memory'),
            ),
            _nav(
              context,
              Icons.image_outlined,
              'Images',
              () => onOpenWorkspace('images'),
            ),
            if (user?.betaTesterApproved == true && betaFeatures)
              _nav(
                context,
                Icons.science_outlined,
                'Beta Tester Tools',
                () => onOpenWorkspace('beta-tools'),
              ),
            const Spacer(),
            _nav(context, Icons.tune, 'Settings', onOpenSettings),
            _nav(context, Icons.logout, 'Sign out', onSignOut),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _nav(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 19, color: Colors.white70),
      title: Text(label, style: const TextStyle(fontSize: 13)),
      onTap: () {
        if (label != 'Sign out') Navigator.pop(context);
        onTap();
      },
    );
  }
}
