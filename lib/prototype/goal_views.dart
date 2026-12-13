import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'dream_views.dart';
import 'journey.dart';
import 'pace.dart';
import 'story_state.dart';

const _lavender = Color(0xFFB7A8FF);

/// "Week 5 of 13 · 3-month goal".
String journeyLine(StoryState s, DateTime now) =>
    'Week ${s.journeyWeek(now)} of ${s.journeyWeeks} · ${Journey.label(s.goal)}';

/// "How long is your goal?": a big readable number with − and + (1 to 12
/// months) and one line of what it means.
class GoalLengthPicker extends StatelessWidget {
  const GoalLengthPicker({
    super.key,
    required this.months,
    required this.onChanged,
    this.min = Journey.minMonths,
    this.showTitle = true,
    this.atTop = false,
  });
  final int months;
  final ValueChanged<int> onChanged;

  /// Already in the house: the line under the number says what a goal
  /// means from there.
  final bool atTop;

  /// The shortest length allowed (an edit can't end in the past).
  final int min;
  final bool showTitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (showTitle) ...[
        Text(
          'How long is your goal?',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
      ],
      Semantics(
        label: 'Goal length',
        value: '$months ${months == 1 ? 'month' : 'months'}',
        increasedValue: '${months + 1} months',
        decreasedValue: '${months - 1} ${months == 2 ? 'month' : 'months'}',
        onIncrease: months < Journey.maxMonths
            ? () => onChanged(months + 1)
            : null,
        onDecrease: months > min ? () => onChanged(months - 1) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            color: RealityTheme.elevated,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              IconButton.filledTonal(
                key: const ValueKey('goalLess'),
                tooltip: 'Shorter',
                onPressed: months > min ? () => onChanged(months - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: ExcludeSemantics(
                  child: Column(
                    children: [
                      Text(
                        '$months',
                        key: const ValueKey('goalMonths'),
                        style: const TextStyle(
                          fontSize: 40,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        months == 1 ? 'month' : 'months',
                        style: const TextStyle(color: RealityTheme.muted),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton.filledTonal(
                key: const ValueKey('goalMore'),
                tooltip: 'Longer',
                onPressed: months < Journey.maxMonths
                    ? () => onChanged(months + 1)
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      ),
      ExcludeSemantics(
        child: Slider(
          key: const ValueKey('goalSlider'),
          value: months.toDouble(),
          min: Journey.minMonths.toDouble(),
          max: Journey.maxMonths.toDouble(),
          divisions: Journey.maxMonths - Journey.minMonths,
          onChanged: (v) => onChanged(v.round() < min ? min : v.round()),
        ),
      ),
      Text(
        atTop ? 'A new pace, in your own house.' : Journey.promise(months),
        key: const ValueKey('goalPromise'),
        style: const TextStyle(color: RealityTheme.muted),
      ),
    ],
  );
}

/// Shown once on Home to someone who had a Story before goals existed.
/// Their journey counts from their first Story. Skip = 3 months.
class GoalQuestionCard extends StatefulWidget {
  const GoalQuestionCard({
    super.key,
    required this.onAnswer,
    required this.busy,
  });
  final ValueChanged<int> onAnswer;
  final bool busy;

  @override
  State<GoalQuestionCard> createState() => _GoalQuestionCardState();
}

class _GoalQuestionCardState extends State<GoalQuestionCard> {
  int months = Journey.defaultMonths;

  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('goalQuestion'),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'NEW: YOUR GOAL SETS THE PACE',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.5,
              color: _lavender,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'How long is your goal?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Text(
            'Counted from your first Story. Change it any time.',
            style: TextStyle(color: RealityTheme.muted),
          ),
          const SizedBox(height: 12),
          GoalLengthPicker(
            months: months,
            showTitle: false,
            onChanged: (v) => setState(() => months = v),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('goalSave'),
                onPressed: widget.busy ? null : () => widget.onAnswer(months),
                child: const Text('Save'),
              ),
              TextButton(
                key: const ValueKey('goalSkip'),
                onPressed: widget.busy
                    ? null
                    : () => widget.onAnswer(Journey.defaultMonths),
                child: const Text('Skip · 3 months'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Edit the goal length, or set a new goal (with a new dream). Returns
/// (months, dream, reward); dream and reward are null when not asked.
class GoalDialog extends StatefulWidget {
  const GoalDialog({
    super.key,
    required this.months,
    this.min = Journey.minMonths,
    this.newGoal = false,
    this.atTop = false,
    this.dream = '',
    this.reward = '',
  });
  final int months, min;
  final bool atTop;

  /// "What's next?": a new goal from today, with a new dream.
  final bool newGoal;
  final String dream, reward;

  @override
  State<GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<GoalDialog> {
  late int months = widget.months.clamp(widget.min, Journey.maxMonths);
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
    title: Text(widget.newGoal ? 'Your next goal' : 'Your goal'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GoalLengthPicker(
          months: months,
          min: widget.min,
          atTop: widget.atTop,
          onChanged: (v) => setState(() => months = v),
        ),
        if (widget.newGoal) ...[
          const SizedBox(height: 12),
          const Text(
            'Starts today. Your home, money and things stay yours.',
            style: TextStyle(color: RealityTheme.muted),
          ),
          const SizedBox(height: 8),
          DreamFields(dream: dream, reward: reward),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('goalDialogSave'),
        onPressed: () => Navigator.pop(context, (
          months,
          widget.newGoal ? dream.text.trim() : null,
          widget.newGoal ? reward.text.trim() : null,
        )),
        child: Text(widget.newGoal ? 'Start this goal' : 'Save'),
      ),
    ],
  );
}

/// "This changes your pace from today. Nothing you've earned is lost."
Future<bool> confirmGoalChange(
  BuildContext context,
  StoryState s,
  int months,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text('Change to ${Journey.label(months)}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This changes your pace from today. '
              'Nothing you’ve earned is lost.',
            ),
            const SizedBox(height: 8),
            Text(
              '${Journey.weeksFor(months)} weeks from '
              '${DateFormat('MMM d').format(s.journeyStart ?? DateTime.now())} '
              'to ${DateFormat('MMM d').format((s.journeyStart ?? DateTime.now()).add(Duration(days: Journey.daysFor(months) - 1)))}.',
              style: const TextStyle(color: RealityTheme.muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const ValueKey('goalConfirm'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Change goal'),
          ),
        ],
      ),
    ) ==
    true;

/// The shortest goal an edit allows now: its end must still be ahead.
int minGoalMonths(StoryState s, DateTime now) {
  final day = s.journeyDay(now);
  for (var m = Journey.minMonths; m <= Journey.maxMonths; m++) {
    if (Journey.daysFor(m) > day) return m;
  }
  return Journey.maxMonths;
}

/// Account: the goal length, the journey so far, and Edit.
class GoalPanel extends StatelessWidget {
  const GoalPanel({
    super.key,
    required this.data,
    required this.now,
    required this.busy,
    required this.onEdit,
  });
  final StoryState data;
  final DateTime now;
  final bool busy;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final end = data.journeyEnd;
    final complete = data.journeyComplete(now);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your goal', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              Journey.label(data.goal),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (end != null) ...[
              Text(
                complete
                    ? 'Finished ${DateFormat('MMM d').format(end.isAfter(now) ? now : end)}'
                    : 'Week ${data.journeyWeek(now)} of ${data.journeyWeeks} · '
                          'last day ${DateFormat('MMM d').format(end.subtract(const Duration(days: 1)))}',
                style: const TextStyle(color: RealityTheme.muted),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (data.journeyDay(now) / data.journeyDays).clamp(
                  0.0,
                  1.0,
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              Journey.promise(data.goal),
              style: const TextStyle(color: RealityTheme.muted),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('editGoal'),
              onPressed: busy ? null : onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(complete ? 'Set a new goal' : 'Edit'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The journey is over: a short celebration and "What's next?".
class JourneyEndCard extends StatelessWidget {
  const JourneyEndCard({
    super.key,
    required this.data,
    required this.now,
    required this.busy,
    required this.onNewGoal,
    required this.onKeepGoing,
  });
  final StoryState data;
  final DateTime now;
  final bool busy;
  final VoidCallback onNewGoal, onKeepGoing;

  @override
  Widget build(BuildContext context) {
    final house = data.reachedHouse;
    final home = data.homeInfo;
    final score = (data.journeyConsistency(now) * 100).round();
    final start = data.journeyStart ?? now;
    final week = Journey.weekOfDay(
      Pace.homeSince(data).difference(start).inDays,
    ).clamp(1, data.journeyWeeks);
    final text = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('journeyEnd'),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F3B4F), RealityTheme.surface],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                house ? Icons.house_rounded : Icons.flag_rounded,
                color: RealityTheme.accent,
                size: 40,
              ),
              const SizedBox(height: 10),
              Text(
                house
                    ? 'You made it home.'
                    : 'Your ${Journey.label(data.goal)} is done.',
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                house
                    ? 'The house, in $week weeks of real effort. '
                          '$score% consistency.'
                    : 'You reached ${home?.name ?? 'a new home'} with '
                          '$score% consistency. The ladder stays open.',
              ),
              const Divider(height: 28),
              Text(
                'WHAT’S NEXT?',
                style: const TextStyle(
                  fontSize: 11,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    key: const ValueKey('newGoal'),
                    onPressed: busy ? null : onNewGoal,
                    child: const Text('Set a new goal'),
                  ),
                  OutlinedButton(
                    key: const ValueKey('keepGoing'),
                    onPressed: busy ? null : onKeepGoing,
                    child: Text(
                      house
                          ? 'Keep going in the house'
                          : 'Keep climbing from here',
                    ),
                  ),
                ],
              ),
              // TRANSPORT LADDER HOOK: a later "getting around" ladder (walk →
              // bus → bike → car) would be offered here for long-term users.
            ],
          ),
        ),
      ),
    );
  }
}
