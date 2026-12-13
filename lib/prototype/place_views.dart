import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'activities.dart';
import 'story_state.dart';

IconData placeIcon(Place p) => switch (p) {
  Place.gym => Icons.fitness_center,
  Place.park => Icons.park_outlined,
  Place.office => Icons.business_outlined,
  Place.jobSite => Icons.warehouse_outlined,
  Place.campus => Icons.school_outlined,
  Place.library => Icons.local_library_outlined,
  Place.cafe => Icons.local_cafe_outlined,
  Place.studio => Icons.music_note_outlined,
  Place.home => Icons.home_outlined,
};

IconData commuteIcon(Commute c) => switch (c) {
  Commute.walk => Icons.directions_walk,
  Commute.bus => Icons.directions_bus_outlined,
  Commute.bike => Icons.directions_bike,
};

/// "Where?": Out (then one of the eight places) or At home.
class WherePicker extends StatelessWidget {
  const WherePicker({super.key, required this.value, required this.onChanged});
  final Place value;
  final ValueChanged<Place> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Where?'),
      const SizedBox(height: 6),
      SegmentedButton<bool>(
        key: const ValueKey('whereOut'),
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
            value: true,
            icon: Icon(Icons.directions_walk),
            label: Text('Out'),
          ),
          ButtonSegment(
            value: false,
            icon: Icon(Icons.home_outlined),
            label: Text('At home'),
          ),
        ],
        selected: {value.out},
        onSelectionChanged: (v) =>
            onChanged(v.first ? (value.out ? value : Place.gym) : Place.home),
      ),
      if (value.out) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in Place.outside)
              ChoiceChip(
                key: ValueKey('place:${p.name}'),
                showCheckmark: false,
                avatar: Icon(placeIcon(p), size: 18),
                label: Text(p.label),
                selected: value == p,
                onSelected: (_) => onChanged(p),
              ),
          ],
        ),
      ],
    ],
  );
}

/// "How do you usually get there?": Walk, Bus or Bike. (The car comes
/// later with the transport ladder, so it isn't offered.)
class CommutePicker extends StatelessWidget {
  const CommutePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final Commute value;
  final ValueChanged<Commute> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('How do you usually get there?'),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final c in Commute.values)
            ChoiceChip(
              key: ValueKey('commute:${c.name}'),
              showCheckmark: false,
              avatar: Icon(commuteIcon(c), size: 18),
              label: Text(c.label),
              selected: value == c,
              onSelected: (_) => onChanged(c),
            ),
        ],
      ),
    ],
  );
}

/// Account: how you get there, and where each activity happens.
class GettingTherePanel extends StatelessWidget {
  const GettingTherePanel({
    super.key,
    required this.data,
    required this.busy,
    required this.onCommute,
    required this.onPlace,
  });
  final StoryState data;
  final bool busy;
  final ValueChanged<Commute> onCommute;
  final void Function(Activity a, Place p) onPlace;

  Future<void> _edit(BuildContext context, Activity a) async {
    var place = a.place;
    final picked = await showDialog<Place>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: Text(a.name),
          content: WherePicker(
            value: place,
            onChanged: (p) => set(() => place = p),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('placeSave'),
              onPressed: () => Navigator.pop(c, place),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (picked != null && picked != a.place) onPlace(a, picked);
  }

  @override
  Widget build(BuildContext context) {
    final timed = data.activities.where((a) => a.timed).toList();
    return Card(
      key: const ValueKey('gettingThere'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Getting there',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            IgnorePointer(
              ignoring: busy,
              child: CommutePicker(value: data.commute, onChanged: onCommute),
            ),
            if (timed.isNotEmpty) const SizedBox(height: 12),
            for (final a in timed)
              ListTile(
                key: ValueKey('where:${a.id}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(placeIcon(a.place), color: RealityTheme.accent),
                title: Text(a.name),
                subtitle: Text(
                  a.place.out ? 'Out · ${a.place.label}' : a.place.label,
                ),
                trailing: const Icon(Icons.chevron_right),
                enabled: !busy && data.clock?.activity != a.id,
                onTap: () => _edit(context, a),
              ),
          ],
        ),
      ),
    );
  }
}
