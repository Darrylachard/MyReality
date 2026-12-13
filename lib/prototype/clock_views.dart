import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import '../home3d/commute.dart';
import 'activities.dart';
import 'clock.dart';
import 'story_state.dart';

/// How the character gets there: the user's real way (walk, bus or bike).
/// TRANSPORT LADDER HOOK: later rungs (used car, dream car) return their
/// own clips here.
CommuteClip commuteFor(StoryState s) => CommuteClip.byId(s.commute.name);

/// What the character carries out: a gym bag for fitness, else a backpack.
String bagFor(Activity? a) =>
    a?.category == PropCategory.fitness ? 'items/gym_bag' : 'props/backpack';

/// "At the gym · 0:42".
String clockLine(StoryState s, DateTime now) {
  final a = s.clockActivity;
  final c = s.clock!;
  return '${a == null ? 'Clocked in' : Clock.away(a)} · '
      '${Clock.elapsed(now.difference(c.start))}';
}

/// Home, while clocked in: the elapsed time and Clock out.
class ClockBanner extends StatelessWidget {
  const ClockBanner({
    super.key,
    required this.story,
    required this.now,
    required this.onClockOut,
    required this.onCancel,
  });

  final StoryState story;
  final DateTime now;
  final VoidCallback? onClockOut, onCancel;

  @override
  Widget build(BuildContext context) {
    final c = story.clock!;
    return Card(
      key: const ValueKey('clockBanner'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: RealityTheme.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    clockLine(story, now),
                    key: const ValueKey('clockLine'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Clocked in at ${DateFormat.jm().format(c.start)}',
              style: const TextStyle(color: RealityTheme.muted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('clockOut'),
                  onPressed: onClockOut,
                  icon: const Icon(Icons.home_outlined),
                  label: const Text('Clock out'),
                ),
                TextButton(
                  key: const ValueKey('clockCancel'),
                  onPressed: onCancel,
                  child: Text(
                    story.clockActivity?.place == Place.home
                        ? 'Didn’t do it'
                        : 'Didn’t go',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum ForgotChoice { now, endTime, cancel }

/// Asked on open when a session ran longer than the target × 3 or past
/// midnight. Nothing is credited until the user chooses.
class ForgotClockDialog extends StatelessWidget {
  const ForgotClockDialog({super.key, required this.story, required this.now});

  final StoryState story;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = story.clock!;
    final a = story.clockActivity;
    final place = a == null ? null : Clock.place(a);
    final crossed = dateOnly(now).isAfter(dateOnly(c.start));
    final started = crossed
        ? '${DateFormat('EEE').format(c.start)} at '
              '${DateFormat.jm().format(c.start)}'
        : DateFormat.jm().format(c.start);
    return AlertDialog(
      key: const ValueKey('forgotClock'),
      scrollable: true,
      title: Text(place == null ? 'Still clocked in?' : 'Still at $place?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('You clocked in at $started.'),
          if (crossed) ...[
            const SizedBox(height: 10),
            const Text(
              'Time counts on the day you started, up to midnight.',
              style: TextStyle(color: RealityTheme.muted),
            ),
          ],
        ],
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          key: const ValueKey('forgotCancel'),
          onPressed: () => Navigator.pop(context, ForgotChoice.cancel),
          child: Text(place == null ? 'Didn’t do it' : 'Didn’t go'),
        ),
        TextButton(
          key: const ValueKey('forgotEndTime'),
          onPressed: () => Navigator.pop(context, ForgotChoice.endTime),
          child: const Text('Enter the real end time'),
        ),
        FilledButton(
          key: const ValueKey('forgotNow'),
          onPressed: () => Navigator.pop(context, ForgotChoice.now),
          child: const Text('Clock out now'),
        ),
      ],
    );
  }
}

/// The real end time, on the day the session started (null: cancelled).
Future<DateTime?> pickEndTime(
  BuildContext context,
  StoryState s,
  DateTime now,
) async {
  final c = s.clock!;
  final guess = c.start.add(Duration(minutes: s.clockTarget));
  final picked = await showTimePicker(
    context: context,
    helpText: 'When did you finish?',
    initialTime: TimeOfDay.fromDateTime(guess.isAfter(now) ? now : guess),
  );
  if (picked == null) return null;
  return DateTime(
    c.start.year,
    c.start.month,
    c.start.day,
    picked.hour,
    picked.minute,
  );
}
