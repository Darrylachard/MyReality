import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'activities.dart';
import 'dream_views.dart';
import 'goal_views.dart';
import 'homes.dart';
import 'housing_view.dart';
import 'journey.dart';
import 'place_views.dart';
import 'plan_views.dart';
import 'story_state.dart';

/// The setup summary's goal line and reward rule.
String setupRulesLine({
  required int? goalMonths,
  required int storyDays,
  required List<Activity> plan,
}) {
  final timed = plan.where((a) => a.timed);
  final days = {for (final a in timed.isEmpty ? plan : timed) ...a.days};
  final weeks = storyDays ~/ 7;
  final goal = goalMonths == null
      ? 'This Story: a $weeks-week chapter'
      : storyDays >= Journey.daysFor(goalMonths)
      ? '$goalMonths-month goal: one $weeks-week Story'
      : '$goalMonths-month goal, made of $weeks-week Stories';
  return '$goal · Plan days ${days.isEmpty ? '–' : daysLabel(days)}\n'
      'Story reward: save \$400, finish what you set out to do, '
      'and do 80% of your plan';
}

/// "You'll do it in 3-week Stories." under the goal length.
String storiesLine(int months) {
  final days = Journey.storyDaysFor(months);
  return days >= Journey.daysFor(months)
      ? 'You’ll do it in one ${days ~/ 7}-week Story.'
      : 'You’ll do it in ${days ~/ 7}-week Stories.';
}

enum SetupStep { plan, goal, yours, summary }

/// Creating a Story, full screen: 1. your plan, 2. your goal (when it is
/// asked), 3. make it yours, then a plain summary and "Start my Story".
/// Back never loses what was typed. Pops the same map the old dialog did.
class StorySetupFlow extends StatefulWidget {
  const StorySetupFlow({
    super.key,
    this.askGoal = false,
    this.storyDays = 21,
    this.goalMonths,
    this.askStart = false,
    this.initial,
    this.startHome,
    this.templateId,
    this.dream = '',
    this.dreamReward = '',
    this.commute = Commute.walk,
  });

  /// How the user usually gets there (life state).
  final Commute commute;

  /// The dream so far (carries over between Stories).
  final String dream, dreamReward;

  /// First Story only, when onboarding didn't ask: where the story starts.
  final bool askStart;

  /// No goal length yet: ask how long the goal is.
  final bool askGoal;

  /// The Story's length when the goal isn't asked here.
  final int storyDays;

  /// The goal length when it isn't asked here.
  final int? goalMonths;

  /// Prefill (title, outcome, why, activities) for the next Story.
  final Map<String, dynamic>? initial;

  /// Picked during onboarding.
  final String? startHome;
  final String? templateId;

  @override
  State<StorySetupFlow> createState() => _StorySetupFlowState();
}

class _StorySetupFlowState extends State<StorySetupFlow> {
  final yoursForm = GlobalKey<FormState>();
  final scroll = ScrollController();
  late final defaults = storyDefaults(widget.templateId);
  late final title = TextEditingController(
    text: widget.initial?['title'] ?? defaults.$1,
  );
  late final outcome = TextEditingController(
    text: widget.initial?['outcome'] ?? defaults.$2,
  );
  late final why = TextEditingController(text: widget.initial?['why'] ?? '');
  late final dream = TextEditingController(text: widget.dream);
  late final reward = TextEditingController(text: widget.dreamReward);
  late List<Activity> plan = List.of(
    (widget.initial?['activities'] as List<Activity>?) ??
        defaultPlan(widget.templateId),
  );
  String? planError;
  late Commute commute = widget.commute;
  bool nextMonday = false;
  int goalMonths = Journey.defaultMonths;
  late String startHome = widget.startHome ?? Homes.firstApartment;

  late final List<SetupStep> steps = [
    SetupStep.plan,
    if (widget.askGoal) SetupStep.goal,
    SetupStep.yours,
    SetupStep.summary,
  ];
  int index = 0;
  SetupStep get step => steps[index];

  int get _storyDays =>
      widget.askGoal ? Journey.storyDaysFor(goalMonths) : widget.storyDays;
  int get _weeks => _storyDays ~/ 7;
  bool get _next => widget.initial != null;

  @override
  void dispose() {
    title.dispose();
    outcome.dispose();
    why.dispose();
    dream.dispose();
    reward.dispose();
    scroll.dispose();
    super.dispose();
  }

  /// Set once the user has moved past the first step: closing from then
  /// on asks first, so nothing typed is lost by one stray tap.
  bool _touched = false;

  void _go(int to) {
    FocusScope.of(context).unfocus();
    setState(() {
      index = to;
      if (to > 0) _touched = true;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> _back() async {
    if (index > 0) return _go(index - 1);
    if (_touched && !await _confirmLeave()) return;
    if (mounted) Navigator.pop(context);
  }

  Future<bool> _confirmLeave() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave setup?'),
          content: const Text('What you entered won’t be kept.'),
          actions: [
            TextButton(
              key: const ValueKey('setupStay'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep going'),
            ),
            TextButton(
              key: const ValueKey('setupLeave'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave'),
            ),
          ],
        ),
      ) ??
      false;

  void _forward() {
    switch (step) {
      case SetupStep.plan:
        String? problem;
        try {
          StoryState.validatePlan(plan);
        } on ArgumentError catch (e) {
          problem = '${e.message}';
        }
        setState(() => planError = problem);
        if (problem != null) return;
      case SetupStep.yours:
        if (!yoursForm.currentState!.validate()) return;
      case SetupStep.goal:
        break;
      case SetupStep.summary:
        Navigator.pop(context, {
          'title': title.text,
          'outcome': outcome.text,
          'why': why.text,
          'activities': plan,
          'nextMonday': nextMonday,
          'startHome': startHome,
          'dream': dream.text.trim(),
          'dreamReward': reward.text.trim(),
          if (widget.askGoal) 'goalMonths': goalMonths,
          'commute': commute.name,
        });
        return;
    }
    _go(index + 1);
  }

  String get _heading => switch (step) {
    SetupStep.plan => 'Your plan',
    SetupStep.goal => 'Your goal',
    SetupStep.yours => 'Make it yours',
    SetupStep.summary => 'Ready to start',
  };

  Widget _planStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.askStart) ...[
        StartHomeChooser(
          value: startHome,
          onChanged: (v) => setState(() => startHome = v),
        ),
        const SizedBox(height: 16),
      ],
      PlanEditor(
        plan: plan,
        onChanged: (v) => setState(() {
          plan = v;
          planError = null;
        }),
      ),
      if (planError != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            planError!,
            key: const ValueKey('planError'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (plan.any((a) => a.timed && a.place.out)) ...[
        const SizedBox(height: 20),
        CommutePicker(
          value: commute,
          onChanged: (v) => setState(() => commute = v),
        ),
      ],
    ],
  );

  Widget _goalStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GoalLengthPicker(
        months: goalMonths,
        onChanged: (v) => setState(() => goalMonths = v),
      ),
      const SizedBox(height: 4),
      Text(
        storiesLine(goalMonths),
        key: const ValueKey('goalStories'),
        style: const TextStyle(color: RealityTheme.muted),
      ),
    ],
  );

  Widget _yoursStep() => Form(
    key: yoursForm,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: const ValueKey('storyName'),
          controller: title,
          decoration: const InputDecoration(labelText: 'Story name'),
          maxLength: 100,
          buildCounter: nearLimitCounter,
          textInputAction: TextInputAction.next,
          validator: (v) => v!.trim().isEmpty ? 'Name your Story' : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const ValueKey('storyOutcome'),
          controller: outcome,
          decoration: const InputDecoration(labelText: 'What will you finish?'),
          maxLength: 200,
          buildCounter: nearLimitCounter,
          // Wraps, so a longer answer is readable.
          minLines: 1,
          maxLines: 3,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          validator: (v) =>
              v!.trim().isEmpty ? 'Say what you want to finish' : null,
        ),
        const SizedBox(height: 16),
        const Text('Start'),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          key: const ValueKey('startWhen'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Today')),
            ButtonSegment(value: true, label: Text('Next Monday')),
          ],
          selected: {nextMonday},
          onSelectionChanged: (v) => setState(() => nextMonday = v.first),
        ),
        const SizedBox(height: 24),
        Text('Optional', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        DreamFields(dream: dream, reward: reward, markOptional: false),
        const SizedBox(height: 8),
        TextFormField(
          key: const ValueKey('storyWhy'),
          controller: why,
          decoration: const InputDecoration(labelText: 'Why this matters'),
          maxLength: 400,
          buildCounter: nearLimitCounter,
          minLines: 1,
          maxLines: 3,
        ),
      ],
    ),
  );

  Widget _summaryStep() {
    final rules = setupRulesLine(
      goalMonths: widget.askGoal ? goalMonths : widget.goalMonths,
      storyDays: _storyDays,
      plan: plan,
    ).split('\n');
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: RealityTheme.muted, fontSize: 13),
          ),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
    final out = plan.any((a) => a.timed && a.place.out);
    return Column(
      key: const ValueKey('setupSummary'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row('Story', title.text.trim()),
        row('You’ll finish', outcome.text.trim()),
        row(
          'Every plan day',
          [for (final a in plan) '${a.name}: ${activitySummary(a)}'].join('\n'),
        ),
        if (out) row('Getting there', commute.label),
        if (widget.askStart)
          row('Starting at', Homes.byId(startHome)?.name ?? ''),
        row('Starts', nextMonday ? 'Next Monday' : 'Today'),
        row('Goal', rules.first.split(' · ').first),
        if (dream.text.trim().isNotEmpty) row('Dream', dream.text.trim()),
        if (reward.text.trim().isNotEmpty)
          row('Real reward', reward.text.trim()),
        const SizedBox(height: 10),
        Text(rules.last, style: const TextStyle(color: RealityTheme.muted)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final last = step == SetupStep.summary;
    // Steps shown as "1 of 3"; the summary isn't counted.
    final counted = steps.length - 1;
    return PopScope(
      canPop: index == 0 && !_touched,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const ValueKey('setupClose'),
            tooltip: index == 0 ? 'Close' : 'Back',
            icon: Icon(index == 0 ? Icons.close : Icons.arrow_back),
            onPressed: _back,
          ),
          title: Text(
            _next ? 'Your next $_weeks-week Story' : 'Your $_weeks-week Story',
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (!last)
                    Text(
                      'Step ${index + 1} of $counted',
                      key: const ValueKey('setupStep'),
                      style: const TextStyle(
                        color: RealityTheme.muted,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    _heading,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  switch (step) {
                    SetupStep.plan => _planStep(),
                    SetupStep.goal => _goalStep(),
                    SetupStep.yours => _yoursStep(),
                    SetupStep.summary => _summaryStep(),
                  },
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                if (index > 0) ...[
                  TextButton(
                    key: const ValueKey('setupBack'),
                    onPressed: _back,
                    child: const Text('Back'),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('setupNext'),
                    onPressed: _forward,
                    child: Text(last ? 'Start my Story' : 'Next'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the setup flow full screen.
Future<Map<String, dynamic>?> showStorySetup(
  BuildContext context,
  StorySetupFlow flow,
) => Navigator.of(context).push<Map<String, dynamic>>(
  MaterialPageRoute(fullscreenDialog: true, builder: (_) => flow),
);
