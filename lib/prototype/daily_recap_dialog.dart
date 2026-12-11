import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'daily_progress.dart';
import '../Avatar/avatar_model.dart';
import '../Avatar/avatar_widget.dart';

/// Acknowledges a persisted update. It never grants or settles earnings.
class DailyRecapDialog extends StatelessWidget {
  final DailyProgress progress;
  final int earnedGross;
  final double earnedHours;
  final String note;

  /// What was recorded, e.g. "45 min · 3/4 habits".
  final String? summary;

  /// First day back after a break: a warm line and the one-time bonus.
  final bool welcomeBack;
  final AvatarModel? avatar;
  final AvatarReaction reaction;

  const DailyRecapDialog({
    super.key,
    required this.progress,
    required this.earnedGross,
    required this.earnedHours,
    required this.note,
    this.summary,
    this.welcomeBack = false,
    this.avatar,
    this.reaction = AvatarReaction.neutral,
  });

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(progress.state.label),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (avatar != null)
            Center(
              child: AvatarWidget(
                avatar: avatar!,
                size: 100,
                reaction: reaction,
                event: reaction == AvatarReaction.neutral ? 0 : 1,
              ),
            ),
          if (welcomeBack) ...[
            const Text(
              'Welcome back. Good to see you.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const Text('+10% on today’s pay, once.'),
            const SizedBox(height: 12),
          ],
          Text(summary ?? '${progress.actualMinutes} minutes recorded today'),
          Text('${progress.completionPercent}% of today’s plan'),
          const SizedBox(height: 16),
          const Text('Earned'),
          Text('+${earnedHours.toStringAsFixed(2)} simulated work hours'),
          Text(
            '+${NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(earnedGross / 100)} pending gross',
          ),
          const SizedBox(height: 8),

          if (progress.actualMinutes > progress.targetMinutes) ...[
            const SizedBox(height: 8),
            const Text('Extra time saved · Pay capped at target'),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Note'),
            Text(note),
          ],
        ],
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}
