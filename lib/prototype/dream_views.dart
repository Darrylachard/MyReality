import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'pace.dart';
import 'plan_views.dart' show nearLimitCounter;

/// The dream and an optional real reward (Story setup and the edit dialog).
class DreamFields extends StatelessWidget {
  const DreamFields({
    super.key,
    required this.dream,
    required this.reward,
    this.markOptional = true,
  });
  final TextEditingController dream, reward;

  /// False when the screen already says these are optional, once.
  final bool markOptional;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextFormField(
        key: const ValueKey('dreamField'),
        controller: dream,
        decoration: InputDecoration(
          labelText: markOptional ? 'Your dream (optional)' : 'Your dream',
          hintText: 'Launch my app · Run a 5K · Move out for real',
        ),
        maxLength: 60,
        buildCounter: nearLimitCounter,
      ),
      const SizedBox(height: 8),
      TextFormField(
        key: const ValueKey('dreamReward'),
        controller: reward,
        decoration: InputDecoration(
          labelText: markOptional
              ? 'A real reward (optional)'
              : 'A real reward',
          hintText: 'The monitor I’ll actually buy',
        ),
        maxLength: 60,
        buildCounter: nearLimitCounter,
      ),
    ],
  );
}

/// Edit the dream from Home. Returns (dream, reward) or null.
class DreamDialog extends StatefulWidget {
  const DreamDialog({super.key, required this.dream, required this.reward});
  final String dream, reward;

  @override
  State<DreamDialog> createState() => _DreamDialogState();
}

class _DreamDialogState extends State<DreamDialog> {
  late final dream = TextEditingController(text: widget.dream);
  late final reward = TextEditingController(text: widget.reward);

  @override
  void dispose() {
    dream.dispose();
    reward.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Your dream'),
    content: DreamFields(dream: dream, reward: reward),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('dreamSave'),
        onPressed: () =>
            Navigator.pop(context, (dream.text.trim(), reward.text.trim())),
        child: const Text('Save'),
      ),
    ],
  );
}

/// Home: the dream, the real reward and the weekly pace toward the next
/// home. The math is behind "How is this worked out?".
class DreamCard extends StatefulWidget {
  const DreamCard({
    super.key,
    required this.dream,
    required this.reward,
    required this.pace,
    required this.onEdit,
    this.journey,
  });

  final String dream, reward;

  /// "Week 5 of 13 · 3-month goal" (null before the journey starts).
  final String? journey;
  final PaceMessage? pace;
  final VoidCallback? onEdit;

  @override
  State<DreamCard> createState() => _DreamCardState();
}

class _DreamCardState extends State<DreamCard> {
  bool showMath = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pace = widget.pace;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'YOUR DREAM',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('editDream'),
                  tooltip: 'Edit your dream',
                  onPressed: widget.onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ],
            ),
            if (widget.dream.isEmpty)
              const Text('What are you really working toward? Add it here.')
            else
              Text(widget.dream, style: text.titleLarge),
            if (widget.reward.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Reward: ${widget.reward}',
                style: const TextStyle(color: RealityTheme.muted),
              ),
            ],
            if (pace != null) ...[
              const Divider(height: 28),
              Text(
                'THIS WEEK',
                style: const TextStyle(
                  fontSize: 11,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (widget.journey != null)
                Text(
                  widget.journey!,
                  key: const ValueKey('journeyLine'),
                  style: const TextStyle(color: RealityTheme.muted),
                ),
              const SizedBox(height: 6),
              Text(
                pace.text,
                key: const ValueKey('paceText'),
                style: text.bodyLarge,
              ),
              TextButton(
                key: const ValueKey('paceMath'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => setState(() => showMath = !showMath),
                child: Text(
                  showMath ? 'Hide the math' : 'How is this worked out?',
                ),
              ),
              if (showMath)
                Text(
                  pace.math,
                  style: const TextStyle(color: RealityTheme.muted),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
