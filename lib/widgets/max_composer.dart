import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The web chat's composer (`.composer`): 21px radius, #0A0A0A surface,
/// #292929 border that lightens on focus, attach, growing text field,
/// voice orb and the round paper-plane send button.
class MaxComposer extends StatefulWidget {
  const MaxComposer({
    super.key,
    required this.controller,
    required this.attachments,
    required this.sending,
    required this.loading,
    required this.listening,
    required this.onSend,
    required this.onAttach,
    required this.onVoice,
    required this.onRemoveAttachment,
  });

  final TextEditingController controller;
  final List<PlatformFile> attachments;
  final bool sending;
  final bool loading;
  final bool listening;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final VoidCallback onVoice;
  final ValueChanged<PlatformFile> onRemoveAttachment;

  @override
  State<MaxComposer> createState() => _MaxComposerState();
}

class _MaxComposerState extends State<MaxComposer> {
  final _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() => _focused = _focus.hasFocus));
    widget.controller.addListener(_onText);
  }

  void _onText() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.dispose();
    super.dispose();
  }

  bool get _canSend =>
      !widget.sending &&
      !widget.loading &&
      (widget.controller.text.trim().isNotEmpty || widget.attachments.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    const muted = Color(0xFFB3B3B3);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: const Color(0xFF0A0A0A),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _focused ? const Color(0xFF555555) : const Color(0xFF292929),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.attachments.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.attachments
                          .map(
                            (f) => Container(
                              padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF141414),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF2C2C2C)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 170),
                                    child: Text(
                                      f.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: widget.sending
                                        ? null
                                        : () => widget.onRemoveAttachment(f),
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(Icons.close, size: 14, color: muted),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _RoundTap(
                      tooltip: 'Attach file',
                      onTap: widget.sending ? null : widget.onAttach,
                      child: SvgPicture.asset(
                        'assets/icons/add-folder-svgrepo-com.svg',
                        width: 22,
                        height: 22,
                        colorFilter: const ColorFilter.mode(Color(0xFFE8E8E8), BlendMode.srcIn),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 9, top: 9),
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focus,
                          minLines: 1,
                          maxLines: 6,
                          maxLength: 32000,
                          textCapitalization: TextCapitalization.sentences,
                          style: const TextStyle(fontSize: 16, height: 1.35, color: Color(0xFFF5F5F5)),
                          cursorColor: const Color(0xFFF5F5F5),
                          decoration: const InputDecoration(
                            hintText: 'Message MAX...',
                            hintStyle: TextStyle(color: Color(0xFF858585), fontSize: 16),
                            counterText: '',
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(horizontal: 6),
                          ),
                        ),
                      ),
                    ),
                    _VoiceOrb(
                      listening: widget.listening,
                      onTap: widget.sending ? null : widget.onVoice,
                    ),
                    const SizedBox(width: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 42,
                      height: 42,
                      margin: const EdgeInsets.only(bottom: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _canSend ? const Color(0xFFF5F5F5) : const Color(0xFF242424),
                        border: Border.all(
                          color: _canSend ? const Color(0xFFF5F5F5) : const Color(0xFF343434),
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _canSend ? widget.onSend : null,
                          child: Center(
                            child: widget.sending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF777777),
                                    ),
                                  )
                                : Padding(
                                    padding: const EdgeInsets.only(left: 1),
                                    child: SvgPicture.asset(
                                      'assets/icons/send-filled.svg',
                                      width: 21,
                                      height: 21,
                                      colorFilter: ColorFilter.mode(
                                        _canSend ? const Color(0xFF050505) : const Color(0xFF777777),
                                        BlendMode.srcIn,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundTap extends StatelessWidget {
  const _RoundTap({required this.child, required this.onTap, required this.tooltip});
  final Widget child;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(width: 38, height: 44, child: Center(child: child)),
      ),
    );
  }
}

/// The colourful MAX voice orb button (web: `.voice-conversation-btn`).
class _VoiceOrb extends StatelessWidget {
  const _VoiceOrb({required this.listening, required this.onTap});
  final bool listening;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: listening ? 'Stop voice input' : 'Talk to MAX',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 40,
          height: 40,
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            boxShadow: listening
                ? const [BoxShadow(color: Color(0x8860A5FA), blurRadius: 14, spreadRadius: 2)]
                : const [],
          ),
          child: ClipOval(child: Image.asset('assets/favicon2.png', fit: BoxFit.cover)),
        ),
      ),
    );
  }
}
