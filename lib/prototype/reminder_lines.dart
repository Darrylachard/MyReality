/// The character's daily reminder lines. Warm, honest and short: no guilt,
/// no threats, no fake urgency. `{home}`, `{next}`, `{dream}`, `{payday}`,
/// `{activity}` and `{minutes}` are filled from the user's real situation;
/// a line whose placeholders can't be filled is skipped.
library;

class ReminderLines {
  ReminderLines._();

  /// Daily reminders (today isn't recorded yet).
  static const daily = [
    'Still at {home}. {minutes} minutes today?',
    'Payday’s {payday}. One more good day helps.',
    '{next} is the next step. A little effort today moves you closer.',
    'Your dream: “{dream}”. Ten minutes counts.',
    'Even a short {activity} session counts today.',
    'Showing up is the hard part. {minutes} minutes?',
    'Small steps still move you out of {home}.',
    'Haven’t logged today yet. Got a few minutes for {activity}?',
    'You’ve done this before. One session today?',
    'Today’s plan is waiting. Start small.',
    '“{dream}” gets closer one day at a time.',
    'A quick {activity} session now, and the evening is yours.',
    'Your room’s ready when you are. {minutes} minutes?',
    '{next} won’t move in by itself. A bit of {activity} today?',
    'No pressure. If today works, log it.',
    'Payday {payday}. Every day you log shows up there.',
    'Make the bed, drink some water, start small.',
    'One honest effort today beats a perfect plan tomorrow.',
    'Still here at {home}. Let’s make today count.',
    'Five minutes is a start. Want to try?',
  ];

  /// After a few ignored reminders: the last one before going quiet.
  static const lastCall = 'Whenever you’re ready, I’ll be here.';
  static const stillClockedIn = 'Still clocked in? Clock out when you’re done.';

  /// Good news.
  static const payday = 'Payday: {amount} landed in Checking.';
  static const paydayRent =
      'Payday: {amount} landed. Enough to catch up your rent.';
  static const paydayMove = 'Payday: you can afford {next} now.';
  static const shield = 'Streak shield earned. One missed day is covered.';

  /// Fills [line]; returns null when a placeholder has no value.
  static String? fill(String line, Map<String, String?> values) {
    var out = line;
    for (final m in RegExp(r'\{(\w+)\}').allMatches(line)) {
      final v = values[m.group(1)];
      if (v == null || v.isEmpty) return null;
      out = out.replaceAll(m.group(0)!, v);
    }
    return out;
  }
}
