import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'reminders.dart';

String clockLabel(BuildContext context, int minute) =>
    TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);

/// Account → Reminders: on/off, daily time and quiet hours.
class ReminderSettingsPanel extends StatelessWidget {
  const ReminderSettingsPanel({
    super.key,
    required this.settings,
    required this.busy,
    required this.onChanged,
    required this.onEnable,
  });

  final ReminderSettings settings;
  final bool busy;
  final ValueChanged<ReminderSettings> onChanged;

  /// Turning on goes through here (explains, then asks for permission).
  final VoidCallback onEnable;

  Future<void> _pick(
    BuildContext context,
    int minute,
    ReminderSettings Function(int) apply,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (picked != null) onChanged(apply(picked.hour * 60 + picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = settings;
    Widget row(String label, String value, VoidCallback? onTap, Key key) =>
        InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(child: Text(label)),
                Flexible(
                  // Tight: the value sits at the card edge, not mid-card.
                  fit: FlexFit.tight,
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const ValueKey('remindersSwitch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Reminders',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text('A nudge on plan days you haven’t logged.'),
              value: s.enabled,
              onChanged: busy
                  ? null
                  : (on) =>
                        on ? onEnable() : onChanged(s.copyWith(enabled: false)),
            ),
            if (s.enabled) ...[
              row(
                'Daily reminder',
                clockLabel(context, s.minuteOfDay),
                () => _pick(
                  context,
                  s.minuteOfDay,
                  (m) => s.copyWith(minuteOfDay: m),
                ),
                const ValueKey('reminderTime'),
              ),
              row(
                'Quiet from',
                clockLabel(context, s.quietStart),
                () => _pick(
                  context,
                  s.quietStart,
                  (m) => s.copyWith(quietStart: m),
                ),
                const ValueKey('quietStart'),
              ),
              row(
                'Quiet until',
                clockLabel(context, s.quietEnd),
                () =>
                    _pick(context, s.quietEnd, (m) => s.copyWith(quietEnd: m)),
                const ValueKey('quietEnd'),
              ),
              SwitchListTile(
                key: const ValueKey('clockNudgeSwitch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('“Still clocked in?”'),
                subtitle: const Text('If a session runs twice its target.'),
                value: s.clockNudge,
                onChanged: busy
                    ? null
                    : (on) => onChanged(s.copyWith(clockNudge: on)),
              ),
              const Text(
                'Goes quiet if you’re away a while. Paused days: no reminders.',
                style: TextStyle(color: RealityTheme.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One line on why, before Android asks for notification permission.
Future<bool> confirmReminders(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Turn on reminders?'),
        content: const Text(
          'Your character can nudge you on plan days you haven’t logged. '
          'Everything stays on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const ValueKey('remindersAllow'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Turn on'),
          ),
        ],
      ),
    ) ==
    true;
