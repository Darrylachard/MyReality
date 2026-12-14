import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';

/// Home's collapsible "Details": everything past the room, today's action
/// and the progress line (session 14: Home reads in five seconds).
class HomeDetails extends StatelessWidget {
  const HomeDetails({
    super.key,
    required this.open,
    required this.onToggle,
    required this.children,
  });

  /// Whether Home starts with Details open. The app starts it closed;
  /// test/flutter_test_config.dart opens it for tests that reach into the
  /// details (plan rows, history, the dream).
  static bool openByDefault = false;

  final bool open;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final body = open
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [const SizedBox(height: 8), ...children],
          )
        : const SizedBox(width: double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            key: const ValueKey('homeDetails'),
            borderRadius: BorderRadius.circular(14),
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Details',
                        style: TextStyle(
                          color: RealityTheme.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: still
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.expand_more,
                        color: RealityTheme.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (still)
          body
        else
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: body,
          ),
      ],
    );
  }
}
