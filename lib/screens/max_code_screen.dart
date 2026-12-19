import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/max_api.dart';
import 'chat_screen.dart';
import 'max_shell.dart';
import 'plans_screen.dart';

enum _CodeAccess { checking, entitled, locked, unavailable }

/// Max Code tab. Max Code is a paid feature, so access is verified against
/// the signed-in MAX account's subscription (MAX Auth) before the coding chat
/// is shown. Anything unverified keeps Max Code locked.
class MaxCodeScreen extends StatefulWidget {
  const MaxCodeScreen({super.key, required this.onSignOut});

  final Future<void> Function() onSignOut;

  @override
  State<MaxCodeScreen> createState() => _MaxCodeScreenState();
}

class _MaxCodeScreenState extends State<MaxCodeScreen> {
  final MaxApi _api = MaxApi();
  _CodeAccess _access = _CodeAccess.checking;

  @override
  void initState() {
    super.initState();
    MaxNav.tab.addListener(_onTab);
    _check();
  }

  void _onTab() {
    if (MaxNav.tab.value == MaxTab.code && _access != _CodeAccess.entitled) {
      _check();
    }
  }

  Future<void> _check() async {
    if (mounted) setState(() => _access = _CodeAccess.checking);
    _CodeAccess next;
    try {
      next = await _api.hasMaxCodeAccess() ? _CodeAccess.entitled : _CodeAccess.locked;
    } catch (_) {
      next = _CodeAccess.unavailable;
    }
    if (mounted) setState(() => _access = next);
  }

  @override
  void dispose() {
    MaxNav.tab.removeListener(_onTab);
    _api.dispose();
    super.dispose();
  }

  Future<void> _openPlans() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlansScreen()));
    if (mounted) _check();
  }

  @override
  Widget build(BuildContext context) {
    switch (_access) {
      case _CodeAccess.entitled:
        return ChatScreen(
          key: const ValueKey('max-code-chat'),
          onSignOut: widget.onSignOut,
          codeMode: true,
        );
      case _CodeAccess.checking:
        return const Scaffold(
          backgroundColor: Colors.black,
          body: Center(child: CircularProgressIndicator()),
        );
      case _CodeAccess.locked:
      case _CodeAccess.unavailable:
        final locked = _access == _CodeAccess.locked;
        return Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0A0A),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFF292929)),
                      ),
                      child: Center(
                        child: SvgPicture.asset(
                          'assets/icons/code.svg',
                          width: 34,
                          height: 34,
                          colorFilter: const ColorFilter.mode(Color(0xFFF5F5F5), BlendMode.srcIn),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'MAX Code',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -.6),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      locked
                          ? 'Max Code requires an active subscription. Choose a plan to unlock coding mode on your MAX account.'
                          : "We couldn't verify your MAX plan right now. Check your connection and try again.",
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFA3A3A3), fontSize: 14.5, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFF5F5F5),
                          foregroundColor: const Color(0xFF050505),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        onPressed: locked ? _openPlans : _check,
                        child: Text(locked ? 'View plans' : 'Try again'),
                      ),
                    ),
                    if (locked)
                      TextButton(
                        onPressed: _check,
                        child: const Text(
                          "I've subscribed — check again",
                          style: TextStyle(color: Color(0xFFA3A3A3)),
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
}
