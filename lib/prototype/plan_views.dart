import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'activities.dart';
import 'daily_progress.dart';
import 'homes.dart';
import 'housing_view.dart';
import 'place_views.dart';

const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _dayFull = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "Mon–Fri", "Every day", "Weekends" or "Mon, Wed, Fri".
String daysLabel(Set<int> days) {
  final d = days.toList()..sort();
  if (d.length == 7) return 'Every day';
  if (d.length == 5 && d.first == 1 && d.last == 5) return 'Mon–Fri';
  if (d.length == 2 && d.first == 6 && d.last == 7) return 'Weekends';
  return d.map((i) => _dayNames[i - 1]).join(', ');
}

/// "60 min · Mon–Fri · Library"; the place is left out when the name
/// already says it ("Gym" at the Gym).
String activitySummary(Activity a) => a.timed
    ? [
        '${a.minutes} min',
        daysLabel(a.days),
        if (!_sameWords(a.place.label, a.name)) a.place.label,
      ].join(' · ')
    : 'Habit · ${daysLabel(a.days)}';

bool _sameWords(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// A character counter that only shows near the limit (it collided with
/// field labels when always on).
Widget? nearLimitCounter(
  BuildContext context, {
  required int currentLength,
  required bool isFocused,
  required int? maxLength,
}) {
  if (maxLength == null || currentLength < maxLength * .8) return null;
  return Text(
    '$currentLength/$maxLength',
    style: const TextStyle(color: RealityTheme.muted, fontSize: 12),
  );
}

/// "How long, on a normal day?": quick choices and a custom amount. Any
/// whole number from 15 to 480 works.
class MinutesChooser extends StatefulWidget {
  const MinutesChooser({
    super.key,
    required this.minutes,
    required this.onChanged,
    this.keyPrefix = '',
  });
  final int minutes;
  final ValueChanged<int> onChanged;
  final String keyPrefix;

  static const quick = [15, 30, 45, 60, 90];
  static const min = 15, max = 480;

  /// Checked against the pay code: a day pays on the share of its plan
  /// done (`StoryState.payFraction`), so a finished short plan pays a full
  /// day, like a finished long one.
  static const note =
      'Pick what you can really do. Finishing a short plan pays the same '
      'as finishing a long one.';

  @override
  State<MinutesChooser> createState() => _MinutesChooserState();
}

class _MinutesChooserState extends State<MinutesChooser> {
  late bool custom = !MinutesChooser.quick.contains(widget.minutes);
  late final text = TextEditingController(
    text: custom ? '${widget.minutes}' : '',
  );

  @override
  void didUpdateWidget(MinutesChooser old) {
    super.didUpdateWidget(old);
    // Changed from outside (the edit dialog): show it the same way.
    if (widget.minutes != old.minutes &&
        widget.minutes != int.tryParse(text.text)) {
      custom = !MinutesChooser.quick.contains(widget.minutes);
      text.text = custom ? '${widget.minutes}' : '';
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  String? get _error {
    if (!custom) return null;
    final m = int.tryParse(text.text);
    return m == null || m < MinutesChooser.min || m > MinutesChooser.max
        ? 'Choose ${MinutesChooser.min} to ${MinutesChooser.max} minutes'
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.keyPrefix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('How long, on a normal day?'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final m in MinutesChooser.quick)
              ChoiceChip(
                key: ValueKey('minutes:$k$m'),
                showCheckmark: false,
                label: Text('$m min'),
                selected: !custom && widget.minutes == m,
                onSelected: (_) {
                  setState(() => custom = false);
                  widget.onChanged(m);
                },
              ),
            ChoiceChip(
              key: ValueKey('minutes:${k}other'),
              showCheckmark: false,
              label: const Text('Other'),
              selected: custom,
              onSelected: (_) => setState(() {
                custom = true;
                text.text = '${widget.minutes}';
              }),
            ),
          ],
        ),
        if (custom)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              key: ValueKey('minutes:${k}custom'),
              controller: text,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              // Darker fill and a thin outline: the theme's fill matches the
              // plan card this sits on, so the field would vanish.
              decoration: InputDecoration(
                fillColor: RealityTheme.surface,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: RealityTheme.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: RealityTheme.accent),
                ),
                labelText: 'Minutes',
                helperText: '${MinutesChooser.min} to ${MinutesChooser.max}',
                errorText: _error,
              ),
              onChanged: (v) {
                setState(() {});
                widget.onChanged(int.tryParse(v) ?? 0);
              },
            ),
          ),
      ],
    );
  }
}

IconData activityIcon(Activity a) => categoryIcon(a.category);

IconData categoryIcon(PropCategory c) => switch (c) {
  PropCategory.fitness => Icons.fitness_center,
  PropCategory.tech => Icons.code,
  PropCategory.study => Icons.menu_book_outlined,
  PropCategory.business => Icons.storefront_outlined,
  PropCategory.creative => Icons.palette_outlined,
  PropCategory.habits => Icons.check_circle_outline,
};

/// Story name and "ready at the end" suggestions for a first activity, so
/// creating a Story stays fast. Users can change both.
(String, String) storyDefaults(String? templateId) => switch (templateId) {
  'gym' => ('Get stronger', 'Train on every planned day this Story'),
  'study' => ('Study every planned day', 'Notes and practice for one topic'),
  'business' => ('Grow my business', 'One real step done, like a first sale'),
  'creative' => ('Make something real', 'One finished piece I can show'),
  'reading' => ('Read more', 'Finish one book'),
  'habits' => ('Build my daily routine', 'Steady habits every day this Story'),
  _ => ('Build my project', 'A working version I can show'),
};

/// The starting plan for a template picked during onboarding.
/// No template: an empty plan (nothing the user didn't pick).
List<Activity> defaultPlan(String? templateId) {
  if (templateId == null) return [];
  if (templateId == 'habits') {
    return [
      for (final id in ['bed', 'shower', 'clean', 'water'])
        ActivityTemplates.byId(id)!.make(),
    ];
  }
  final t = ActivityTemplates.byId(templateId);
  return t == null ? [] : [t.make()];
}

/// Seven day toggles.
class DayChips extends StatelessWidget {
  const DayChips({
    super.key,
    required this.days,
    required this.onChanged,
    this.allowed,
    this.keyPrefix = '',
  });
  final Set<int> days;
  final ValueChanged<Set<int>> onChanged;

  /// Keeps keys unique when several day rows are on one screen.
  final String keyPrefix;

  /// Days that may be picked (null = all).
  final Set<int>? allowed;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (var i = 1; i <= 7; i++)
        Builder(
          builder: (context) {
            final on = days.contains(i);
            final enabled = allowed == null || allowed!.contains(i);
            return Semantics(
              label: _dayFull[i - 1],
              selected: on,
              button: true,
              enabled: enabled,
              excludeSemantics: true,
              child: InkResponse(
                key: ValueKey('day:$keyPrefix$i'),
                radius: 24,
                onTap: enabled
                    ? () => onChanged(on ? days.difference({i}) : {...days, i})
                    : null,
                child: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? RealityTheme.accent : RealityTheme.elevated,
                    border: Border.all(
                      color: on ? RealityTheme.accent : RealityTheme.border,
                    ),
                  ),
                  child: Text(
                    _dayLetters[i - 1],
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: !enabled
                          ? RealityTheme.border
                          : on
                          ? RealityTheme.background
                          : RealityTheme.muted,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ],
  );
}

/// The daily plan in Story setup: activities and habits, add / edit /
/// remove.
class PlanEditor extends StatelessWidget {
  const PlanEditor({super.key, required this.plan, required this.onChanged});
  final List<Activity> plan;
  final ValueChanged<List<Activity>> onChanged;

  Future<void> _edit(
    BuildContext context, {
    Activity? existing,
    ActivityKind? kind,
  }) async {
    final result = await showDialog<Activity>(
      context: context,
      builder: (_) => ActivityEditDialog(
        existing: existing,
        kind: existing?.kind ?? kind!,
        taken: {
          for (final a in plan)
            if (a.id != existing?.id) a.id,
        },
        planDays: {
          for (final a in plan)
            if (a.timed && a.id != existing?.id) ...a.days,
        },
      ),
    );
    if (result == null) return;
    onChanged([
      for (final a in plan) a.id == existing?.id ? result : a,
      if (existing == null) result,
    ]);
  }

  void _replace(Activity a) =>
      onChanged([for (final b in plan) b.id == a.id ? a : b]);

  /// A timed activity: its time and days right here, so they are easy to
  /// see and change.
  Widget _timedCard(BuildContext context, Activity a) {
    final where = _sameWords(a.place.label, a.name) ? null : a.place.label;
    return Container(
      key: ValueKey('plan:${a.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 14),
      decoration: BoxDecoration(
        color: RealityTheme.elevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RealityTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(activityIcon(a), color: RealityTheme.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (where != null)
                      Text(
                        where,
                        style: const TextStyle(
                          color: RealityTheme.muted,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('edit:${a.id}'),
                tooltip: 'Change ${a.name}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(context, existing: a),
              ),
              IconButton(
                tooltip: 'Remove ${a.name}',
                icon: const Icon(Icons.close),
                onPressed: () => onChanged([...plan]..remove(a)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MinutesChooser(
                  key: ValueKey('chooser:${a.id}'),
                  keyPrefix: '${a.id}:',
                  minutes: a.minutes,
                  onChanged: (m) => _replace(a.copyWith(minutes: m)),
                ),
                const SizedBox(height: 12),
                const Text('Days'),
                const SizedBox(height: 6),
                DayChips(
                  keyPrefix: '${a.id}:',
                  days: a.days,
                  onChanged: (d) => _replace(a.copyWith(days: d)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timed = plan.where((a) => a.timed).toList();
    final habits = plan.where((a) => !a.timed).toList();
    Widget row(Activity a) => ListTile(
      key: ValueKey('plan:${a.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(activityIcon(a), color: RealityTheme.accent),
      title: Text(a.name),
      subtitle: Text(activitySummary(a)),
      onTap: () => _edit(context, existing: a),
      trailing: IconButton(
        tooltip: 'Remove ${a.name}',
        icon: const Icon(Icons.close),
        onPressed: () => onChanged([...plan]..remove(a)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your daily plan', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 2),
        const Text(
          'Timed activities and quick habits. Habits count for up to a quarter of a day.',
          style: TextStyle(color: RealityTheme.muted, fontSize: 13),
        ),
        for (final a in timed) _timedCard(context, a),
        if (timed.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              MinutesChooser.note,
              key: ValueKey('minutesNote'),
              style: TextStyle(color: RealityTheme.muted, fontSize: 13),
            ),
          ),
        if (habits.isNotEmpty) const SizedBox(height: 8),
        for (final a in habits) row(a),
        if (plan.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text('Add what you’ll work on.'),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('addActivity'),
              onPressed: plan.length >= 12
                  ? null
                  : () => _edit(context, kind: ActivityKind.timed),
              icon: const Icon(Icons.add),
              label: const Text('Activity'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('addHabit'),
              onPressed: plan.length >= 12
                  ? null
                  : () => _edit(context, kind: ActivityKind.habit),
              icon: const Icon(Icons.add),
              label: const Text('Habit'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Add or edit one activity or habit: pick a template or name your own,
/// then minutes (timed), days and the room-prop family.
class ActivityEditDialog extends StatefulWidget {
  const ActivityEditDialog({
    super.key,
    this.existing,
    required this.kind,
    this.taken = const {},
    this.planDays = const {},
  });
  final Activity? existing;
  final ActivityKind kind;

  /// Ids already in the plan.
  final Set<String> taken;

  /// Days of the other timed activities (habits count on plan days).
  final Set<int> planDays;

  @override
  State<ActivityEditDialog> createState() => _ActivityEditDialogState();
}

class _ActivityEditDialogState extends State<ActivityEditDialog> {
  late String? templateId = widget.existing == null
      ? null
      : ActivityTemplates.byId(widget.existing!.id) == null
      ? null
      : widget.existing!.id;
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late int minutes = widget.existing?.minutes ?? ActivityTemplates.startMinutes;
  late Set<int> days = widget.existing?.days ?? Activity.weekdays;
  late PropCategory category =
      widget.existing?.category ??
      (widget.kind == ActivityKind.habit
          ? PropCategory.habits
          : PropCategory.study);
  bool categoryTouched = false;
  late Place place =
      widget.existing?.place ??
      ActivityTemplates.placeFor('', '', category, widget.kind);
  late bool placeTouched = widget.existing != null;
  String? error;

  /// The default place for what's typed so far, unless the user chose one.
  void _guessPlace() {
    if (placeTouched || !timed) return;
    place = ActivityTemplates.placeFor(
      templateId ?? '',
      name.text,
      category,
      widget.kind,
    );
  }

  bool get timed => widget.kind == ActivityKind.timed;
  List<ActivityTemplate> get templates =>
      timed ? ActivityTemplates.timed : ActivityTemplates.habits;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _pick(ActivityTemplate t) => setState(() {
    templateId = t.id;
    name.text = t.name;
    category = t.category;
    error = null;
    _guessPlace();
  });

  String _customId(String n) {
    final base =
        'custom_${n.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
    var id = base;
    for (var i = 2; widget.taken.contains(id); i++) {
      id = '${base}_$i';
    }
    return id;
  }

  void _save() {
    final n = name.text.trim();
    final m = minutes;
    String? problem;
    if (n.isEmpty) problem = 'Give it a short name';
    if (timed && (m < 15 || m > 480)) problem = 'Choose 15–480 minutes';
    if (days.isEmpty) problem = 'Pick at least one day';
    final template = templateId == null
        ? null
        : ActivityTemplates.byId(templateId!);
    final id =
        widget.existing?.id ??
        (template != null && template.name == n ? template.id : _customId(n));
    if (widget.existing == null && widget.taken.contains(id)) {
      problem = '$n is already in your plan';
    }
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    Navigator.pop(
      context,
      Activity(
        id: id,
        name: n,
        kind: widget.kind,
        minutes: timed ? m : 0,
        days: days,
        category: category,
        place: timed ? place : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      widget.existing != null
          ? 'Edit ${widget.existing!.name}'
          : timed
          ? 'Add an activity'
          : 'Add a habit',
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.existing == null) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in templates)
                ChoiceChip(
                  key: ValueKey('template:${t.id}'),
                  label: Text(t.name),
                  selected: templateId == t.id,
                  onSelected: widget.taken.contains(t.id)
                      ? null
                      : (_) => _pick(t),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          key: const ValueKey('activityName'),
          controller: name,
          maxLength: 40,
          buildCounter: nearLimitCounter,
          decoration: InputDecoration(
            labelText: timed ? 'Name' : 'Habit',
            hintText: timed ? 'e.g. Guitar practice' : 'e.g. Stretch',
          ),
          onChanged: (v) => setState(() {
            error = null;
            if (templateId != null &&
                v.trim() != ActivityTemplates.byId(templateId!)?.name) {
              templateId = null;
            }
            if (!categoryTouched && templateId == null) {
              category = ActivityTemplates.guessCategory(v, widget.kind);
            }
            _guessPlace();
          }),
        ),
        if (timed) ...[
          const SizedBox(height: 8),
          MinutesChooser(
            key: const ValueKey('activityMinutes'),
            minutes: minutes,
            onChanged: (m) => setState(() {
              minutes = m;
              error = null;
            }),
          ),
          const SizedBox(height: 6),
          const Text(
            MinutesChooser.note,
            style: TextStyle(color: RealityTheme.muted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
        const Text('Days'),
        const SizedBox(height: 4),
        DayChips(
          days: days,
          onChanged: (v) => setState(() {
            days = v;
            error = null;
          }),
        ),
        if (!timed && widget.planDays.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Habits count on days with a timed activity.',
              style: TextStyle(color: RealityTheme.muted, fontSize: 12),
            ),
          ),
        if (timed) ...[
          const SizedBox(height: 12),
          WherePicker(
            value: place,
            onChanged: (p) => setState(() {
              place = p;
              placeTouched = true;
            }),
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<PropCategory>(
          key: const ValueKey('activityCategory'),
          initialValue: category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Shows in your room as'),
          items: [
            for (final c in PropCategory.values)
              DropdownMenuItem(value: c, child: Text(c.label)),
          ],
          onChanged: (v) => setState(() {
            category = v!;
            categoryTouched = true;
            _guessPlace();
          }),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('activitySave'),
        onPressed: _save,
        child: Text(widget.existing == null ? 'Add' : 'Save'),
      ),
    ],
  );
}

/// "Record today": minutes for each timed activity, a check for each habit,
/// and an optional note. Totals replace earlier ones and can't go down.
class TodayDialog extends StatefulWidget {
  const TodayDialog({
    super.key,
    required this.plan,
    required this.done,
    this.note = '',
  });
  final DayPlan plan;

  /// What's already saved today (activity id → minutes or 1).
  final Map<String, int> done;
  final String note;

  @override
  State<TodayDialog> createState() => _TodayDialogState();
}

class _TodayDialogState extends State<TodayDialog> {
  final form = GlobalKey<FormState>();
  late final fields = {
    for (final a in widget.plan.timedItems)
      a.id: TextEditingController(text: '${widget.done[a.id] ?? 0}'),
  };
  late final habits = {
    for (final a in widget.plan.habitItems) a.id: (widget.done[a.id] ?? 0) > 0,
  };
  late final note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Record today'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final a in widget.plan.timedItems)
              TextFormField(
                key: ValueKey('minutes:${a.id}'),
                controller: fields[a.id],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: widget.plan.timedItems.length == 1
                      ? 'Total minutes today'
                      : '${a.name}: total minutes today',
                  helperText: 'Planned: ${a.minutes} min',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  final old = widget.done[a.id] ?? 0;
                  return n == null ||
                          n < old ||
                          n > DailyProgress.maximumDailyMinutes
                      ? 'Enter your total, between $old and ${DailyProgress.maximumDailyMinutes}'
                      : null;
                },
              ),
            if (widget.plan.habitItems.isNotEmpty) const SizedBox(height: 8),
            for (final a in widget.plan.habitItems)
              CheckboxListTile(
                key: ValueKey('habit:${a.id}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(a.name),
                // A habit saved as done stays done.
                value: habits[a.id],
                onChanged: (widget.done[a.id] ?? 0) > 0
                    ? null
                    : (v) => setState(() => habits[a.id] = v!),
              ),
            TextFormField(
              key: const ValueKey('todayNote'),
              controller: note,
              maxLength: 400,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            const Text('Extra time is saved. Pay stops at your daily plan.'),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, {
              'items': <String, int>{
                for (final e in fields.entries) e.key: int.parse(e.value.text),
                for (final e in habits.entries)
                  if (e.value) e.key: 1,
              },
              'note': note.text,
            });
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}

/// First run, on Home before any Story: three short screens, then the
/// character and the Story. Skip (page 1 only) jumps to the first choice;
/// nothing is picked for the user. Respects reduced motion.
class OnboardingView extends StatefulWidget {
  const OnboardingView({super.key, required this.onFinish, this.busy = false});

  /// Called with the chosen start home and activity template id (or
  /// 'habits').
  final void Function(String startHome, String templateId) onFinish;
  final bool busy;

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  int page = 0;
  String startHome = Homes.momsPlace;

  /// Nothing until the user picks: no plan they didn't choose.
  String? templateId;

  void _next() {
    if (page == 2) {
      if (templateId != null) widget.onFinish(startHome, templateId!);
      return;
    }
    setState(() => page++);
  }

  Widget _pageBody(BuildContext context) => switch (page) {
    0 => Column(
      key: const ValueKey('intro:0'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your effort builds your life',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Do the real thing: the gym, study, your project, your habits. '
          'Your character earns a better home for it.',
          style: TextStyle(color: RealityTheme.muted),
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: Image.asset(
              'assets/home3d/studio/room.jpg',
              fit: BoxFit.cover,
              cacheWidth: 900,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: RealityTheme.elevated),
            ),
          ),
        ),
      ],
    ),
    1 => Column(
      key: const ValueKey('intro:1'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pick where you start',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        StartHomeChooser(
          showTitle: false,
          value: startHome,
          onChanged: (v) => setState(() => startHome = v),
        ),
      ],
    ),
    _ => Column(
      key: const ValueKey('intro:2'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pick what you’re working on',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        const Text(
          'You can add more, and daily habits, next.',
          style: TextStyle(color: RealityTheme.muted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in ActivityTemplates.timed)
              ChoiceChip(
                key: ValueKey('intro:${t.id}'),
                showCheckmark: false,
                label: Text(t.name),
                avatar: Icon(activityIcon(t.make()), size: 18),
                selected: templateId == t.id,
                onSelected: (_) => setState(() => templateId = t.id),
              ),
            ChoiceChip(
              key: const ValueKey('intro:habits'),
              showCheckmark: false,
              label: const Text('Daily habits'),
              avatar: const Icon(Icons.check_circle_outline, size: 18),
              selected: templateId == 'habits',
              onSelected: (_) => setState(() => templateId = 'habits'),
            ),
          ],
        ),
      ],
    ),
  };

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.of(context).disableAnimations;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: i == page ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: i == page
                          ? RealityTheme.accent
                          : RealityTheme.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                const Spacer(),
                Semantics(
                  label: 'Step ${page + 1} of 3',
                  child: const SizedBox.shrink(),
                ),
                // Pages 2 and 3 are choices: no Skip there.
                if (page == 0)
                  TextButton(
                    key: const ValueKey('introSkip'),
                    onPressed: widget.busy
                        ? null
                        : () => setState(() => page = 1),
                    child: const Text('Skip'),
                  )
                else
                  const SizedBox(height: 48),
              ],
            ),
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              child: _pageBody(context),
            ),
            const SizedBox(height: 20),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: 4,
              children: [
                if (page > 0)
                  TextButton(
                    key: const ValueKey('introBack'),
                    onPressed: () => setState(() => page--),
                    child: const Text('Back'),
                  )
                else
                  const SizedBox.shrink(),
                FilledButton(
                  key: const ValueKey('introNext'),
                  onPressed: widget.busy || (page == 2 && templateId == null)
                      ? null
                      : _next,
                  child: Text(page == 2 ? 'Create my character' : 'Next'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Life happens" (replaces Call In): pick a reason, then pause today (the
/// day doesn't count as missed) or just note it (the old Call In).
/// Returns (reason, pause) or null.
class LifeHappensDialog extends StatefulWidget {
  const LifeHappensDialog({
    super.key,
    required this.pausesLeft,
    required this.maxPauses,
    this.blocked,
  });
  final int pausesLeft, maxPauses;

  /// Why pausing isn't possible today (null = it is).
  final String? blocked;

  static const reasons = ['Sick', 'Family', 'Overwhelmed', 'Work', 'Other'];

  @override
  State<LifeHappensDialog> createState() => _LifeHappensDialogState();
}

class _LifeHappensDialogState extends State<LifeHappensDialog> {
  String? reason;

  @override
  Widget build(BuildContext context) {
    final canPause = widget.blocked == null && widget.pausesLeft > 0;
    return AlertDialog(
      scrollable: true,
      title: const Text('Life happens'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('What’s going on?'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in LifeHappensDialog.reasons)
                ChoiceChip(
                  key: ValueKey('reason:$r'),
                  label: Text(r),
                  selected: reason == r,
                  onSelected: (_) => setState(() => reason = r),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            canPause
                ? 'Pause today: your streak and progress stay safe. '
                      'No pay today. Bills and rent are the same; '
                      'rent waits if money’s short.'
                : widget.blocked ??
                      'No pause days left this Story. You can still note it.',
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.pausesLeft} of ${widget.maxPauses} pause days left',
            style: const TextStyle(color: RealityTheme.muted),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('noteOnly'),
          onPressed: reason == null
              ? null
              : () => Navigator.pop(context, (reason!, false)),
          child: const Text('Just note it'),
        ),
        FilledButton(
          key: const ValueKey('pauseToday'),
          onPressed: reason == null || !canPause
              ? null
              : () => Navigator.pop(context, (reason!, true)),
          child: const Text('Pause today'),
        ),
      ],
    );
  }
}

/// Small shield icons for the streak row.
class ShieldRow extends StatelessWidget {
  const ShieldRow({super.key, required this.shields, required this.max});
  final int shields, max;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$shields of $max streak shields',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < max; i++)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Icon(
              i < shields ? Icons.shield : Icons.shield_outlined,
              size: 18,
              color: i < shields
                  ? const Color(0xFFB7A8FF)
                  : RealityTheme.border,
            ),
          ),
      ],
    ),
  );
}
