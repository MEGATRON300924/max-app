import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/welcome_prompts.dart';
import 'max_orb.dart';

export '../services/welcome_prompts.dart' show WelcomePrompt;

/// Native port of the MAX Chat web welcome screen (`#welcomeScreen`):
/// MAX Orb, "The Max AI Ecosystem" wordmark, heading and the rotating
/// "try this prompt" line with blinking caret. Tapping the rotating prompt
/// fills the composer, exactly like the web chat.
class ChatWelcomeView extends StatefulWidget {
  const ChatWelcomeView({
    super.key,
    this.animation,
    required this.promptIndex,
    required this.onPromptSelected,
    this.activePrompts,
  });

  /// Kept for call-site compatibility; the orb is now the real MAX Orb video.
  final Animation<double>? animation;
  final int promptIndex;
  final ValueChanged<String> onPromptSelected;

  /// Full rotation (school role + personalised + general). Defaults to the
  /// six general prompts.
  final List<WelcomePrompt>? activePrompts;

  static const _globe =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="12" cy="12" r="10"/><path stroke-linecap="round" stroke-linejoin="round" d="M22 12h-10m1-9.95S16 6 16 12s3 9.95 3 9.95M11 2.05S8 6 8 12s3 9.95 3 9.95M2.63 15.5H12m-9.37-7h18.74"/><path stroke-linecap="round" stroke-linejoin="round" d="m22 12-3-2m3 2-3 2"/></svg>';
  static const _home =
      '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 19h3v-5q0-.425.288-.712T10 13h4q.425 0 .713.288T15 14v5h3v-9l-6-4.5L6 10zm-2 0v-9q0-.475.213-.9t.587-.7l6-4.5q.525-.4 1.2-.4t1.2.4l6 4.5q.375.275.588.7T20 10v9q0 .825-.588 1.413T18 21h-4q-.425 0-.712-.288T13 20v-5h-2v5q0 .425-.288.713T10 21H6q-.825 0-1.412-.587T4 19"/></svg>';
  static const _code =
      '<svg viewBox="0 0 24 24" fill="currentColor"><path d="m12.89 3 1.96.4L11.11 21l-1.96-.4zm6.7 9L16 8.41V5.58L22.42 12L16 18.41v-2.83zM1.58 12 8 5.58v2.83L4.41 12L8 15.58v2.83z"/></svg>';
  static const _bulb =
      '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M10 18q-.825 0-1.412-.587T8 16v-1.25q-1.425-.975-2.212-2.5T5 9q0-2.925 2.038-4.962T12 2t4.963 2.038T19 9q0 1.725-.788 3.238T16 14.75V16q0 .825-.587 1.413T14 18zm0-2h4v-1.775q0-.25.113-.475t.312-.35l.425-.3q1.025-.7 1.588-1.787T17 9q0-2.075-1.463-3.537T12 4T8.463 5.463T7 9q0 1.225.563 2.313T9.15 13.1l.425.3q.2.125.313.35t.112.475zm0 6q-.425 0-.712-.288T9 21t.288-.712T10 20h4q.425 0 .713.288T15 21t-.288.713T14 22z"/></svg>';
  static const _fire =
      '<svg viewBox="0 0 24 24" fill="currentColor"><path opacity=".5" d="M12.83 21.8C15.96 21.17 20 18.93 20 13.11c0-5.29-3.87-8.82-6.66-10.43-.62-.36-1.34.11-1.34.82v1.83c0 1.44-.61 4.07-2.29 5.17-.86.56-1.79-.28-1.89-1.3l-.09-.84c-.1-.97-1-1.56-1.87-.89C4.46 10.46 3 12.33 3 15.11c0 5.85 4.29 7.89 7.93 6.69z"/><path d="M8 18.44c0 2.62 2.11 3.43 3.42 3.54 1.31-.2 3.58-1.49 3.58-4.54 0-1.3-.82-2.1-1.46-2.47-.2-.11-.34.03-.36.26-.06.72-.75 1.29-1.22.74-.42-.48-.59-1.19-.59-1.64v-.59c0-.35-.36-.59-.66-.41C9.5 14 8 15.39 8 18.44z"/></svg>';

  /// Same prompts, order and wording as `generalPrompts` in js/chat.js.
  static const prompts = <WelcomePrompt>[
    WelcomePrompt('surf the web',
        'Search the web and help me find useful, up-to-date information about ', svg: _globe),
    WelcomePrompt('manage your smart home', 'Help me manage my smart home. ', svg: _home),
    WelcomePrompt('code', 'Help me write, understand, or debug code. ', svg: _code),
    WelcomePrompt('learn something new',
        'Teach me something new in a clear, step-by-step way. ', svg: _bulb),
    WelcomePrompt('bring your ideas to life',
        'Help me turn an idea into a practical plan. ', svg: _fire),
    WelcomePrompt('Play a song', 'Play a song ',
        asset: 'assets/icons/music-library-svgrepo-com.svg'),
  ];

  static int get promptCount => prompts.length;

  @override
  State<ChatWelcomeView> createState() => _ChatWelcomeViewState();
}

class _ChatWelcomeViewState extends State<ChatWelcomeView>
    with TickerProviderStateMixin {
  static const _accent = Color(0xFF9DBBFF);
  static const _caret = Color(0xFF7EA5FF);

  late final AnimationController _float;
  late final AnimationController _blink;

  @override
  void initState() {
    super.initState();
    // max-orb-float: 6s ease-in-out, -7px at the midpoint.
    _float = AnimationController(vsync: this, duration: const Duration(seconds: 3))
      ..repeat(reverse: true);
    // max-caret-blink: 1.05s, steps(2).
    _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 1050))
      ..repeat();
  }

  @override
  void dispose() {
    _float.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final list = (widget.activePrompts == null || widget.activePrompts!.isEmpty)
        ? ChatWelcomeView.prompts
        : widget.activePrompts!;
    final prompt = list[widget.promptIndex % list.length];

    final intro = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _float,
          builder: (context, child) {
            final t = reduceMotion ? 0.0 : Curves.easeInOut.transform(_float.value);
            return Transform.translate(offset: Offset(0, -7 * t), child: child);
          },
          child: const MaxOrb(size: 156),
        ),
        const SizedBox(height: 5),
        _brandMark(),
        const SizedBox(height: 13),
        const Text(
          'MAX AI is here to help you',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFFF4F6FF),
            fontSize: 28,
            height: 1.08,
            fontWeight: FontWeight.w600,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 10),
        _rotatingLine(prompt),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              // max-welcome-copy-in: 0.72s fade + 12px rise.
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 720),
                curve: const Cubic(.16, 1, .3, 1),
                builder: (context, value, child) => Opacity(
                  opacity: value.clamp(0.0, 1.0),
                  child: Transform.translate(offset: Offset(0, 12 * (1 - value)), child: child),
                ),
                child: intro,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _brandMark() {
    const base = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      height: 1.2,
      letterSpacing: -0.81,
    );
    return Semantics(
      label: 'The Max AI Ecosystem',
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(style: base, children: const [
            TextSpan(text: 'The ', style: TextStyle(color: Color(0xFF7DD3FC))),
            TextSpan(text: 'M', style: TextStyle(color: Color(0xFFF472B6))),
            TextSpan(text: 'a', style: TextStyle(color: Color(0xFFFB7185))),
            TextSpan(text: 'x', style: TextStyle(color: Color(0xFFEF4444))),
            TextSpan(text: ' AI Ecosystem', style: TextStyle(color: Color(0xFFF5F5F5))),
          ]),
        ),
      ),
    );
  }

  Widget _rotatingLine(WelcomePrompt prompt) {
    const fontSize = 13.0;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) => AnimatedBuilder(
                animation: animation,
                builder: (context, _) {
                  final v = animation.value;
                  final sigma = 3 * (1 - v);
                  Widget result = child;
                  if (sigma > 0.05) {
                    result = ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                      child: result,
                    );
                  }
                  return Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: Transform.translate(offset: Offset(0, 7 * (1 - v)), child: result),
                  );
                },
              ),
              child: _promptButton(prompt, fontSize),
            ),
          ),
          const SizedBox(width: 2),
          AnimatedBuilder(
            animation: _blink,
            builder: (context, _) => Opacity(
              opacity: _blink.value < 0.5 ? 1 : 0,
              child: Container(
                width: 2,
                height: fontSize * .95,
                decoration: BoxDecoration(
                  color: _caret,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _promptButton(WelcomePrompt prompt, double fontSize) {
    Widget? icon;
    if (prompt.svg != null) {
      icon = SvgPicture.string(
        prompt.svg!.replaceAll('currentColor', '#9dbbff'),
        width: fontSize,
        height: fontSize,
      );
    } else if (prompt.asset != null) {
      icon = SvgPicture.asset(
        prompt.asset!,
        width: fontSize,
        height: fontSize,
        colorFilter: prompt.tintAsset
            ? const ColorFilter.mode(Colors.white, BlendMode.srcIn)
            : null,
      );
    }
    return Semantics(
      button: true,
      label: 'Try this prompt: ${prompt.label}',
      child: InkWell(
        key: ValueKey(prompt.label),
        borderRadius: BorderRadius.circular(5),
        onTap: () => widget.onPromptSelected(prompt.prompt),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(3, 1, 3, 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[icon, const SizedBox(width: 5)],
              Flexible(
                child: Text(
                  prompt.label,
                  style: TextStyle(
                    color: _accent,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.55,
                    decoration: TextDecoration.underline,
                    decorationColor: const Color(0x59829AFF),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
