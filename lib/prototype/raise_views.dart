import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'raises.dart';
import 'story_state.dart';

String _wage(int cents) =>
    '${NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(cents / 100)}/h';

/// The raise that landed on [payday], if any (for the pay statement).
Raise? raiseOn(StoryState s, String payday) {
  for (final r in s.raises) {
    if (r.from == payday) return r;
  }
  return null;
}

/// The wage once [raise] applies: the base plus every raise up to it.
int wageAfter(StoryState s, Raise raise) {
  final i = s.raises.indexOf(raise);
  return Raises.wageWith(i + 1);
}

/// Account → Payday: where the user stands on raises, in one or two lines.
class RaiseProgressLine extends StatelessWidget {
  const RaiseProgressLine({super.key, required this.data, required this.now});
  final StoryState data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final held = data.raises.length;
    final thisGoal = data.raisesThisGoal;
    final String line;
    if (held >= Raises.lifetime) {
      line = 'Raises: all ${Raises.lifetime} earned. Top wage.';
    } else if (thisGoal >= Raises.perGoal) {
      line =
          'Raises: ${Raises.perGoal} of ${Raises.perGoal} this goal. '
          'A new goal can earn more.';
    } else {
      final (units, _) = data.raiseProgress(dateOnly(now));
      final left = (Raises.units - units).ceil().clamp(1, Raises.units);
      line =
          'Next raise: about $left more full day${left == 1 ? '' : 's'} '
          '(days you do 90% of your plan or more)';
    }
    final goalLine = held >= Raises.lifetime || thisGoal >= Raises.perGoal
        ? null
        : 'Raises this goal: $thisGoal of ${Raises.perGoal}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (held > 0)
          Text(
            '$held raise${held == 1 ? '' : 's'} earned · '
            '+${_wage(held * Raises.stepCents)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        Text(line, style: const TextStyle(color: RealityTheme.muted)),
        if (goalLine != null)
          Text(goalLine, style: const TextStyle(color: RealityTheme.muted)),
      ],
    );
  }
}

/// The raise moment on Home: shown once per raise, after the payday that
/// earned it. No flat cartoon next to the 3D character: an accent icon.
class RaiseCard extends StatelessWidget {
  const RaiseCard({
    super.key,
    required this.data,
    required this.busy,
    required this.onDone,
  });
  final StoryState data;
  final bool busy;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final raise = data.raises.last;
    final wage = wageAfter(data, raise);
    final text = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('raiseCard'),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1C4A48), RealityTheme.surface],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: RealityTheme.accentSoft,
                ),
                child: const Icon(
                  Icons.trending_up,
                  color: RealityTheme.accent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PAYDAY',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                        color: RealityTheme.accent,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'You earned a raise: ${_wage(wage)}',
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text('Consistency pays.'),
                    const SizedBox(height: 4),
                    Text(
                      'From this pay period. Yours to keep.',
                      style: const TextStyle(color: RealityTheme.muted),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const ValueKey('raiseDone'),
                      onPressed: busy ? null : onDone,
                      child: const Text('Nice'),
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
