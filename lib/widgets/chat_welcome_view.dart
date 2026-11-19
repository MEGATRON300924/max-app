import 'package:flutter/material.dart';

class ChatWelcomeView extends StatelessWidget {
  const ChatWelcomeView({
    super.key,
    required this.animation,
    required this.promptIndex,
    required this.onPromptSelected,
  });

  final Animation<double> animation;
  final int promptIndex;
  final ValueChanged<String> onPromptSelected;

  static const prompts = <List<String>>[
    ['surf the web', 'Search the web and help me find useful, up-to-date information about '],
    ['manage your smart home', 'Help me manage my smart home. '],
    ['code', 'Help me write, understand, or debug code. '],
    ['learn something new', 'Teach me something new in a clear, step-by-step way. '],
    ['bring your ideas to life', 'Help me turn an idea into a practical plan. '],
    ['Play a song', 'Play a song '],
  ];

  static int get promptCount => prompts.length;

  @override
  Widget build(BuildContext context) {
    final prompt = prompts[promptIndex % prompts.length];

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: animation,
                    builder: (context, child) {
                      final angle = animation.value * 6.283185;
                      return SizedBox(
                        width: 108,
                        height: 108,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Transform.rotate(
                              angle: angle,
                              child: Container(
                                width: 108,
                                height: 108,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF60A5FA).withOpacity(.3),
                                  ),
                                ),
                              ),
                            ),
                            Transform.rotate(
                              angle: -angle,
                              child: Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF22D3EE).withOpacity(.25),
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const RadialGradient(
                                  colors: [
                                    Color(0xFF60A5FA),
                                    Color(0xFF2563EB),
                                    Color(0xFF111827),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF3B82F6).withOpacity(.45),
                                    blurRadius: 28,
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.auto_awesome, size: 30),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'The MAX AI Ecosystem',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'MAX AI is here to help you',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.7,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  Material(
                    color: const Color(0xFF17171D),
                    borderRadius: BorderRadius.circular(28),
                    child: InkWell(
                      onTap: () => onPromptSelected(prompt[1]),
                      borderRadius: BorderRadius.circular(28),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.language,
                              size: 17,
                              color: Color(0xFF93C5FD),
                            ),
                            const SizedBox(width: 9),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              child: Text(
                                prompt[0],
                                key: ValueKey(prompt[0]),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFFE4E4E7),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.arrow_forward,
                              size: 14,
                              color: Colors.white38,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Or start with something',
                    style: TextStyle(fontSize: 12, color: Colors.white38),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 9,
                    runSpacing: 9,
                    children: [
                      _welcomeCard(
                        context,
                        Icons.search,
                        'Research',
                        'Find current answers',
                        'Search the web and help me research a topic.',
                      ),
                      _welcomeCard(
                        context,
                        Icons.code,
                        'Build',
                        'Create or debug code',
                        'Help me build something with code.',
                      ),
                      _welcomeCard(
                        context,
                        Icons.school_outlined,
                        'Learn',
                        'Understand something new',
                        'Teach me something new, step by step.',
                      ),
                      _welcomeCard(
                        context,
                        Icons.auto_awesome,
                        'Create',
                        'Bring an idea to life',
                        'Help me develop an idea into a practical plan.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcomeCard(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    String prompt,
  ) {
    return SizedBox(
      width: (MediaQuery.sizeOf(context).width - 68) / 2,
      child: Material(
        color: const Color(0xFF121216),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => onPromptSelected(prompt),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon, size: 19, color: const Color(0xFF93C5FD)),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF737373),
                        ),
                      ),
                    ],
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
