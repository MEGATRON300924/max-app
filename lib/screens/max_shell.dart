import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/auth_service.dart';
import '../services/preferences_service.dart';
import 'chat_screen.dart';
import 'max_code_screen.dart';
import 'school_screen.dart';

abstract final class MaxTab {
  static const chat = 0;
  static const code = 1;
  static const school = 2;
}

/// App-wide selected tab, so the drawer and other screens can switch tabs.
abstract final class MaxNav {
  static final ValueNotifier<int> tab = ValueNotifier<int>(MaxTab.chat);
}

/// Signed-out users land directly in the guest chat (no welcome gate).
/// Signed-in users also get the three bottom buttons: Chat, Max Code, School.
class MaxShell extends StatefulWidget {
  const MaxShell({super.key});

  @override
  State<MaxShell> createState() => _MaxShellState();
}

class _MaxShellState extends State<MaxShell> {
  final Set<int> _visited = {MaxTab.chat};

  Future<void> _signOut() async {
    MaxNav.tab.value = MaxTab.chat;
    _visited
      ..clear()
      ..add(MaxTab.chat);
    await MaxAuthService.instance.signOut();
    await MaxUiPreferences.load();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: MaxAuthService.instance.changes,
      builder: (context, _, __) {
        final auth = MaxAuthService.instance;
        if (!auth.isSignedIn) {
          return ChatScreen(key: const ValueKey('guest-chat'), onSignOut: _signOut);
        }
        final userId = auth.user?.id ?? 'user';
        return ValueListenableBuilder<int>(
          valueListenable: MaxNav.tab,
          builder: (context, tab, __) {
            _visited.add(tab);
            return Scaffold(
              backgroundColor: Colors.black,
              resizeToAvoidBottomInset: true,
              body: MediaQuery.removePadding(
                context: context,
                removeBottom: true,
                child: IndexedStack(
                  index: tab,
                  children: [
                    ChatScreen(key: ValueKey('chat-$userId'), onSignOut: _signOut),
                    _visited.contains(MaxTab.code)
                        ? MaxCodeScreen(key: ValueKey('code-$userId'), onSignOut: _signOut)
                        : const SizedBox.shrink(),
                    _visited.contains(MaxTab.school)
                        ? const SchoolScreen()
                        : const SizedBox.shrink(),
                  ],
                ),
              ),
              bottomNavigationBar: MaxBottomBar(
                selected: tab,
                onSelected: (value) => MaxNav.tab.value = value,
              ),
            );
          },
        );
      },
    );
  }
}

/// Three-button bottom bar (Chat, Max Code, School) styled like the new
/// Claude / ChatGPT mobile navigation: icon-only with a soft selected pill.
class MaxBottomBar extends StatelessWidget {
  const MaxBottomBar({super.key, required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(top: BorderSide(color: Color(0xFF1A1A1A))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              _item(MaxTab.chat, 'Chat', (c) => Icon(
                    selected == MaxTab.chat
                        ? Icons.chat_bubble_rounded
                        : Icons.chat_bubble_outline_rounded,
                    size: 24,
                    color: c,
                  )),
              _item(MaxTab.code, 'Max Code', (c) => SvgPicture.asset(
                    'assets/icons/code.svg',
                    width: 25,
                    height: 25,
                    colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
                  )),
              _item(MaxTab.school, 'School', (c) => SvgPicture.asset(
                    'assets/icons/home.svg',
                    width: 25,
                    height: 25,
                    colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int index, String label, Widget Function(Color) icon) {
    final active = selected == index;
    final color = active ? const Color(0xFFF5F5F5) : const Color(0xFF8A8A8A);
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        child: InkResponse(
          onTap: () => onSelected(index),
          radius: 36,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: 76,
              height: 44,
              decoration: BoxDecoration(
                color: active ? const Color(0xFF1E1E1E) : Colors.transparent,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Center(child: icon(color)),
            ),
          ),
        ),
      ),
    );
  }
}
