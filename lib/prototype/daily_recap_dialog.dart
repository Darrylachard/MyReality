import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'daily_progress.dart';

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

  /// When this pay arrives (the next payday), if known.
  final DateTime? payday;

  /// Today already had pay before this update ("You earned $X more").
  final bool more;

  const DailyRecapDialog({
    super.key,
    required this.progress,
    required this.earnedGross,
    required this.earnedHours,
    required this.note,
    this.summary,
    this.welcomeBack = false,
    this.payday,
    this.more = false,
  });

  static String money(int cents) =>
      NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(cents / 100);

  /// "You earned $21.50 today", in plain words (task 17).
  String get earnedLine => earnedGross > 0
      ? 'You earned ${money(earnedGross)}${more ? ' more' : ''} today'
      : more
      ? 'No extra pay: today’s plan is already paid'
      : 'No pay yet today';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(progress.state.label),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
          Text(
            earnedLine,
            key: const ValueKey('recapEarned'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (earnedGross > 0 && payday != null)
            Text(
              'Paid ${DateFormat('EEE, MMM d').format(payday!)}, '
              'before tax and bills',
            ),
          if (progress.actualMinutes > progress.targetMinutes) ...[
            const SizedBox(height: 8),
            const Text('Extra time is saved. Pay stops at your daily plan.'),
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
