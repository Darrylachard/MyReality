import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'activities.dart';
import 'plan_views.dart' show categoryIcon;
import 'room_props.dart';
import 'story_state.dart';

String hoursText(int minutes) {
  final h = minutes / 60;
  if (h == h.roundToDouble()) return '${h.round()} h';
  return '${h.toStringAsFixed(1)} h';
}

/// Home: what the user's effort has put in the room, and what's next.
class RoomPropsCard extends StatelessWidget {
  const RoomPropsCard({
    super.key,
    required this.catalog,
    required this.story,
    required this.waiting,
    required this.onManage,
  });

  final PropCatalog catalog;
  final StoryState story;

  /// Earned props with no spot in this home.
  final int waiting;
  final VoidCallback? onManage;

  @override
  Widget build(BuildContext context) {
    final minutes = RoomProps.minutes(story);
    final cats = RoomProps.categories(catalog, story);
    final earned = RoomProps.earned(catalog, story);
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'WHAT YOUR WORK BUILT',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (cats.isEmpty)
              const Text(
                'Your habits keep the room tidy. Timed work adds things.',
              ),
            for (final c in cats) ...[
              Row(
                children: [
                  Icon(categoryIcon(c), size: 20, color: RealityTheme.accent),
                  const SizedBox(width: 12),
                  Expanded(child: Text(c.label, style: text.titleSmall)),
                  Text(hoursText(minutes[c] ?? 0)),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 32, top: 2, bottom: 12),
                child: Text(
                  _nextLine(c),
                  key: ValueKey('nextProp:${c.name}'),
                  style: const TextStyle(color: RealityTheme.muted),
                ),
              ),
            ],
            if (waiting > 0)
              Text(
                waiting == 1
                    ? '1 more thing fits in a bigger home.'
                    : '$waiting more things fit in a bigger home.',
                style: const TextStyle(color: RealityTheme.muted),
              ),
            if (earned.isNotEmpty || cats.isNotEmpty)
              TextButton(
                key: const ValueKey('manageProps'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: onManage,
                child: const Text('Show or hide things'),
              ),
          ],
        ),
      ),
    );
  }

  String _nextLine(PropCategory c) {
    final next = RoomProps.next(catalog, story, c);
    if (next == null) return 'Everything earned. Keep going.';
    return 'Next: ${next.prop.label} in ${hoursText(next.minutesToGo)}';
  }
}

/// Show or hide each earned prop. Hidden props stay earned.
class RoomPropsSheet extends StatefulWidget {
  const RoomPropsSheet({
    super.key,
    required this.catalog,
    required this.story,
    required this.onToggle,
  });

  final PropCatalog catalog;
  final StoryState story;

  /// Returns false if saving failed (the switch then stays as it was).
  final Future<bool> Function(String id, bool show) onToggle;

  @override
  State<RoomPropsSheet> createState() => _RoomPropsSheetState();
}

class _RoomPropsSheetState extends State<RoomPropsSheet> {
  late final hidden = {...widget.story.propsHidden};

  @override
  Widget build(BuildContext context) {
    final earned = RoomProps.earned(widget.catalog, widget.story);
    final habits = widget.catalog.props.where((p) => p.rule != null).toList();
    final groups = [
      for (final c in PropCategory.values)
        if (c != PropCategory.habits)
          (c, widget.catalog.ladder(c).where((p) => earned.contains(p.id))),
    ].where((g) => g.$2.isNotEmpty).toList();
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
        children: [
          Text('In your room', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text(
            'Earned things stay yours. Hide any you don’t want to see.',
            style: TextStyle(color: RealityTheme.muted),
          ),
          for (final (c, props) in groups) ...[
            const SizedBox(height: 14),
            Text(c.label, style: Theme.of(context).textTheme.titleSmall),
            for (final p in props) _toggle(p),
          ],
          const SizedBox(height: 14),
          Text(
            PropCategory.habits.label,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const Text(
            'These follow today and the last 7 days.',
            style: TextStyle(color: RealityTheme.muted),
          ),
          for (final p in habits) _toggle(p),
        ],
      ),
    );
  }

  Widget _toggle(PropDef p) => SwitchListTile(
    key: ValueKey('prop:${p.id}'),
    contentPadding: EdgeInsets.zero,
    title: Text(p.label),
    value: !hidden.contains(p.id),
    onChanged: (show) async {
      setState(() => show ? hidden.remove(p.id) : hidden.add(p.id));
      if (!await widget.onToggle(p.id, show) && mounted) {
        setState(() => show ? hidden.add(p.id) : hidden.remove(p.id));
      }
    },
  );
}
