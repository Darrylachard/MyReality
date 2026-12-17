import 'dart:async';
import 'dart:convert';

import '../design/reality_theme.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../Avatar/avatar_creation_page.dart';
import '../Avatar/avatar_model.dart';
import '../Avatar/avatar_widget.dart';
import 'backup_restore.dart';
import 'credits_page.dart';
import 'story_repository.dart';
import 'story_state.dart';
import 'pay_statement_sheet.dart';
import 'daily_recap_dialog.dart';
import 'life_feedback.dart';
import '../home3d/home_room.dart';
import 'shop_catalog.dart';
import 'shop_view.dart';
import 'homes.dart';
import 'housing_view.dart';
import 'activities.dart';
import 'plan_views.dart';
import 'notification_scheduler.dart';
import 'reminder_views.dart';
import 'reminders.dart';
import 'dream_views.dart';
import 'pace.dart';
import 'room_props.dart';
import 'room_props_views.dart';
import 'clock.dart';
import 'clock_views.dart';
import 'goal_views.dart';
import 'journey.dart';
import 'raise_views.dart';
import 'place_views.dart';
import 'home_details.dart';
import 'feedback.dart';
import '../home3d/home_scene.dart' show HomeScene, HomeDressing, PropRequest;

String dollars(int cents) =>
    NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(cents / 100);
String shortDate(DateTime date) => DateFormat('MMM d').format(date);

class PrototypePage extends StatefulWidget {
  const PrototypePage({
    super.key,
    this.now = DateTime.now,
    this.boxName = 'account',
    this.notifications = const NoNotifications(),
  });
  final DateTime Function() now;

  /// Local reminders (the real scheduler only in the real app).
  final NotificationScheduler notifications;

  /// Always 'account' except for debug-only fixtures (see debug_fixtures).
  final String boxName;
  @override
  State<PrototypePage> createState() => _PrototypePageState();
}

class _PrototypePageState extends State<PrototypePage>
    with WidgetsBindingObserver {
  StoryRepository? repository;
  String? loadError;
  bool busy = false;
  int tab = 0;

  /// Home's Details section (closed: the room, today's action, progress).
  bool detailsOpen = HomeDetails.openByDefault;
  AvatarReaction reaction = AvatarReaction.neutral;
  int reactionEvent = 0;
  String? reactionCaption;

  /// Set when takeout was just bought: Home plays the delivery once.
  bool pendingDelivery = false;

  /// Set right after moving: Home plays the moving-in moment once.
  bool pendingMoveIn = false;

  /// Clock in / out: the moment Home plays once (its caption), the bag
  /// carried, the recap shown after coming home, and whether the
  /// forgot-to-clock-out question was asked this open.
  String? pendingHeadingOut;
  String? pendingComingHome;
  String clockBag = 'items/gym_bag';

  /// Where the clock-in / clock-out moment goes (or At home: no trip).
  Place clockPlace = Place.gym;
  Future<void> Function()? _afterComingHome;
  bool _forgotAsked = false;

  /// True while a clock-in is being saved: the room isn't shown "away"
  /// before heading out plays.
  bool _clockSaving = false;

  /// The room on Home; null context when it isn't built (scrolled away).
  final _roomKey = GlobalKey(debugLabel: 'homeRoom');
  bool get _roomShown => _roomKey.currentContext != null;
  Timer? timer;
  Timer? reactionTimer;

  /// Activity props (null until loaded, or if the catalogue is missing).
  PropCatalog? propCatalog;
  StoryState get data => repository!.state;
  DateTime get now => widget.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startTimer();
  }

  /// The once-a-minute refresh (clock line, day change) runs only while the
  /// app is on screen (session 14: no timers in the background).
  void _startTimer() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  Future<void> _load() async {
    try {
      repository = StoryRepository(Hive.box<dynamic>(widget.boxName));
      await _change((_) {});
      unawaited(_loadProps());
      unawaited(_askForgot());
    } catch (e) {
      if (mounted) {
        setState(
          () => loadError =
              'Your saved data could not be loaded. It has not been reset.\n$e',
        );
      }
    }
  }

  /// The room props catalogue arrives after the Story: the Story never waits
  /// for it. Props the effort earned are then recorded for good (if busy,
  /// the next change records them; they show either way).
  Future<void> _loadProps() async {
    try {
      final c = await PropCatalog.load();
      if (!mounted) return;
      propCatalog = c;
      final earned = RoomProps.derived(c, data);
      if (data.started && !data.propsEarned.containsAll(earned)) {
        await _change((_) {});
      } else {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Room props unavailable. $e');
    }
  }

  Future<void> _refresh() async {
    if (!mounted || busy || repository == null || loadError != null) return;
    if (data.started &&
        !(data.ended(now) &&
            data.stubs.isNotEmpty &&
            data.stubs.last.periodEnd == dateKey(data.lastDate)) &&
        !dateOnly(now).isBefore(data.nextPayday) &&
        data.nextPayday.compareTo(data.finishDate) <= 0) {
      await _change((_) {});
    } else {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      timer?.cancel();
      timer = null;
    }
    if (state == AppLifecycleState.resumed) {
      _startTimer();
      _refresh();
      _askForgot();
      // Opening the app restarts the reminder back-off.
      _reschedule();
    }
  }

  ReminderSettings get _reminders => ReminderSettings.fromMap(data.reminders);

  void _reschedule() {
    if (repository == null || loadError != null) return;
    widget.notifications.replaceAll(
      ReminderPlanner.plan(data, now, _reminders),
    );
  }

  Future<void> _enableReminders() async {
    if (!await confirmReminders(context) || !mounted) return;
    final allowed = await widget.notifications.requestPermission();
    if (!mounted) return;
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are off for MyReality in phone settings.',
          ),
        ),
      );
      return;
    }
    await _change(
      (s) => s.reminders = _reminders.copyWith(enabled: true).toMap(),
    );
  }

  Future<bool> _change(
    void Function(StoryState) command, {
    DateTime? at,
  }) async {
    if (busy || repository == null) return false;
    setState(() => busy = true);
    try {
      final before = data;
      await repository!.update(at ?? now, (s) {
        command(s);
        // Props earned by effort are kept for good.
        final c = propCatalog;
        if (c != null) s.propsEarned.addAll(RoomProps.derived(c, s));
      });
      final feedback = LifeFeedback.between(before, data, dateKey(at ?? now));
      _reschedule();
      if (mounted) {
        setState(() {
          if (feedback != null) {
            reaction = feedback.reaction;
            reactionCaption = feedback.caption;
            reactionEvent++;
            reactionTimer?.cancel();
            reactionTimer = Timer(const Duration(seconds: 3), () {
              if (mounted) setState(() => reaction = AvatarReaction.neutral);
            });
          }
        });
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Not saved: ${switch (e) {
                StateError(:final message) => message,
                ArgumentError(:final message) => '$message',
                _ => '$e',
              }}',
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    reactionTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Widget panel(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  Widget line(String title, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(title)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  Widget page(List<Widget> children) => ListView(
    key: ValueKey(tab),
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: children,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MyReality'),
        actions: [
          if (repository != null && loadError == null)
            IconButton(
              key: const ValueKey('inbox'),
              tooltip: data.unreadCount == 0
                  ? 'Inbox'
                  : 'Inbox, ${data.unreadCount} unread',
              icon: Badge(
                isLabelVisible: data.unreadCount > 0,
                label: Text('${data.unreadCount}'),
                child: const Icon(Icons.mail_outline),
              ),
              onPressed: _openInbox,
            ),
          IconButton(
            tooltip: 'About MyReality',
            icon: const Icon(Icons.info_outline),
            onPressed: _about,
          ),
        ],
        bottom: busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: SafeArea(
        child: loadError != null
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(loadError!),
                      const SizedBox(height: 16),
                      FilledButton.tonalIcon(
                        onPressed: busy ? null : _restore,
                        icon: const Icon(Icons.settings_backup_restore),
                        label: const Text('Restore from backup'),
                      ),
                    ],
                  ),
                ),
              )
            : repository == null
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: [home, shop, account][tab](),
                ),
              ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            label: 'Shop',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            label: 'Account',
          ),
        ],
      ),
    );
  }

  Widget home() {
    final today = data.entry(dateKey(now));
    final ended = data.ended(now);
    return page([
      _welcome(),
      if (data.needsGoalQuestion)
        GoalQuestionCard(
          busy: busy,
          onAnswer: (m) => _change((s) => s.setGoal(now, m)),
        ),
      if (data.showJourneyEnd(now))
        JourneyEndCard(
          data: data,
          now: now,
          busy: busy,
          onNewGoal: _newGoal,
          onKeepGoing: () => _change((s) => s.journeyAck = true),
        ),
      if (data.raises.length > data.raisesSeen)
        RaiseCard(
          data: data,
          avatar: AvatarModel.fromMap(data.avatar),
          busy: busy,
          onDone: () => _change((s) => s.raisesSeen = s.raises.length),
        ),
      if (data.started) _weekStrip(),
      if (data.started) _scene(),
      if (data.clock != null && pendingComingHome == null && !_clockSaving)
        ClockBanner(
          story: data,
          now: now,
          onClockOut: busy ? null : () => _clockOut(),
          onCancel: busy ? null : _cancelClock,
        ),
      if (!data.started && data.home == null && data.history.isEmpty)
        OnboardingView(
          busy: busy,
          onSkip: () => _begin(),
          onFinish: (startHome, templateId) async {
            await _avatar();
            if (mounted) {
              await _begin(startHome: startHome, templateId: templateId);
            }
          },
        )
      else if (!data.started)
        panel('New Story', [
          Text(
            'A ${Journey.storyDaysFor(data.goal) ~/ 7}-week chapter of your '
            'goal. Your home and money carry over.',
            style: const TextStyle(color: RealityTheme.muted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : () => _begin(),
            child: const Text('Create my Story'),
          ),
        ])
      else ...[
        if (ended)
          _cycleResults()
        else if (data.clock == null)
          _todayCard(today),
        HomeDetails(
          open: detailsOpen,
          onToggle: () => setState(() => detailsOpen = !detailsOpen),
          children: [
            if (!ended && data.scheduled(dateOnly(now)) && !data.paused(now))
              panel('Today’s plan', _today(today)),
            DreamCard(
              dream: data.dream,
              reward: data.dreamReward,
              journey: data.journeyStart == null
                  ? null
                  : journeyLine(data, now),
              pace: Pace.of(data, now),
              onEdit: busy ? null : _editDream,
            ),
            _propsCard(),
            panel(ended ? 'Story complete' : data.title, [
              Text(
                '${shortDate(data.startDate)} – ${shortDate(data.lastDate)} · Review ${shortDate(data.finishDate)}',
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value:
                    ((dateOnly(now).difference(data.startDate).inHours / 24) /
                            data.storyDays)
                        .clamp(0.0, 1.0),
              ),
              const SizedBox(height: 8),
              Text(
                ended
                    ? 'Story finished'
                    : '${data.scheduledDays.where((d) => !d.isBefore(dateOnly(now))).length} plan days left',
              ),
              line(
                'Recorded effort',
                '${data.work.fold<int>(0, (sum, entry) => sum + entry.minutes)} minutes',
              ),
              if (data.activities.any((a) => !a.timed))
                line(
                  'Habits done',
                  '${data.work.fold<int>(0, (n, e) => n + data.planOn(DateTime.parse(e.day)).habitsDone(data.doneIn(e)))}',
                ),
              TextButton.icon(
                onPressed: _openTimeline,
                icon: const Icon(Icons.history),
                label: const Text('View History'),
              ),
              line('Progress', '${(data.consistency(now) * 100).round()}%'),
              line(
                'Showed up',
                '${data.participationDays(now)} / ${data.dueDays(now).length} due days',
              ),
              _streakLine(),
              line(
                'Goals met',
                '${data.targetMetDays} / ${data.scheduledDays.length}',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('I finished what I set out to do'),
                subtitle: Text(data.deliverable),

                value: data.deliverableDone,
                onChanged: busy
                    ? null
                    : (v) => _change((s) => s.deliverableDone = v!),
              ),
              if (data.why.isNotEmpty) Text('Your why: “${data.why}”'),
            ]),
            _workHistory(),
          ],
        ),
      ],
      if (!data.started) _scene(),
    ]);
  }

  /// The finished Story's results and the way on (outside Details).
  Widget _cycleResults() => panel('Story results', [
    line('Longest streak', '${data.longestStreak} days'),
    line('Net pay earned', dollars(data.stubs.fold(0, (n, p) => n + p.net))),
    line('Saved toward your reward', dollars(data.savings)),
    Text(
      data.deliverableDone
          ? 'You finished what you set out to do.'
          : 'Not finished yet. It still counts.',
    ),
    const SizedBox(height: 14),
    const Text(
      'Your home, money and things carry over.',
      style: TextStyle(color: RealityTheme.muted),
    ),
    const SizedBox(height: 10),
    FilledButton(
      key: const ValueKey('startNext'),
      onPressed: busy ? null : _begin,
      child: Text('Start Story #${data.storyNumber + 1}'),
    ),
  ]);

  /// Today's one action on the first screen: clock in to the first timed
  /// activity, else record. Null when today has nothing to do.
  Activity? get _primaryClockIn {
    final day = dateOnly(now);
    if (data.clock != null || !data.scheduled(day) || data.paused(now)) {
      return null;
    }
    final progress = data.progressFor(data.entry(dateKey(now)), day);
    if (progress.targetMet) return null;
    final timed = data.planOn(day).timedItems;
    return timed.isEmpty ? null : timed.first;
  }

  /// The first screen's card: one progress line and one action.
  Widget _todayCard(WorkEntry? today) {
    final day = dateOnly(now);
    if (!data.scheduled(day)) {
      return panel(
        now.isBefore(data.startDate)
            ? 'Your Story starts ${shortDate(data.startDate)}'
            : 'Planned rest',
        const [Text('Rest day')],
      );
    }
    if (data.paused(now)) return panel('Today', _today(today));
    final progress = data.progressFor(today, day);
    final locked = busy || data.settledDay(now) || today?.legacy == true;
    final clockIn = _primaryClockIn;
    return panel('Today', [
      Row(
        children: [
          Expanded(
            child: Text(
              progress.state.label,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${progress.completionPercent}%',
            style: const TextStyle(color: RealityTheme.muted),
          ),
        ],
      ),
      const SizedBox(height: 10),
      LinearProgressIndicator(value: progress.completion),
      const SizedBox(height: 16),
      SizedBox(
        width: double.infinity,
        child: clockIn != null
            ? FilledButton.icon(
                key: ValueKey('clockIn:${clockIn.id}'),
                onPressed: locked ? null : () => _clockIn(clockIn),
                icon: const Icon(Icons.timer_outlined),
                label: Text(Clock.button(clockIn)),
              )
            : FilledButton(
                key: const ValueKey('recordToday'),
                onPressed: locked ? null : _record,
                child: Text(today != null ? 'Update today' : 'Record today'),
              ),
      ),
    ]);
  }

  Widget _weekStrip() {
    final monday = dateOnly(now).subtract(Duration(days: now.weekday - 1));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(7, (i) {
          final date = monday.add(Duration(days: i));
          final scheduled = data.scheduled(date);
          final progress = data
              .progressFor(data.entry(dateKey(date)))
              .completion;
          final current = dateKey(date) == dateKey(now);
          final paused = data.paused(date);
          return Semantics(
            label:
                '${DateFormat('EEEE MMM d').format(date)}, ${paused
                    ? 'Paused'
                    : scheduled
                    ? '${(progress * 100).round()} percent recorded'
                    : 'Rest day'}',
            child: Column(
              children: [
                Text(
                  DateFormat('EEEEE').format(date),
                  style: const TextStyle(
                    color: RealityTheme.muted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 30,
                  height: 30,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: paused
                            ? 1
                            : scheduled
                            ? progress.clamp(0.0, 1.0)
                            : 0,
                        color: paused ? const Color(0xFFB7A8FF) : null,
                        strokeWidth: 2,
                        backgroundColor: RealityTheme.elevated,
                      ),
                      Text(
                        '${date.day}',
                        style: TextStyle(
                          fontSize: 12,
                          color: current
                              ? RealityTheme.accent
                              : RealityTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _welcome() {
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat('EEEE, MMMM d').format(now).toUpperCase(),
            style: const TextStyle(
              color: RealityTheme.muted,
              fontSize: 11,
              letterSpacing: 1.7,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$greeting.',
            style: const TextStyle(
              fontSize: 26,
              height: 1.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
            ),
          ),
        ],
      ),
    );
  }

  /// The Today panel's body: status, the day's items and the actions.
  List<Widget> _today(WorkEntry? today) {
    if (data.paused(now)) {
      return [
        Text(
          'Paused · ${data.pauses[dateKey(now)]}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text('Today doesn’t count as missed. Streak frozen, no pay.'),
        Text(
          '${data.pausesLeft} of ${StoryState.maxPauses} pause days left',
          style: const TextStyle(color: RealityTheme.muted),
        ),
        const SizedBox(height: 14),
        OutlinedButton(
          key: const ValueKey('undoPause'),
          onPressed: busy || data.settledDay(now)
              ? null
              : () => _change((s) => s.unpause(now)),
          child: const Text('Undo pause'),
        ),
      ];
    }
    final plan = data.planOn(dateOnly(now));
    final done = data.doneIn(today);
    final progress = data.progressFor(today, dateOnly(now));
    final locked = busy || data.settledDay(now) || today?.legacy == true;
    // The first screen already has the progress line and one action
    // (_todayCard); here are the items and the other actions.
    final primary = _primaryClockIn;
    final recordHere = data.clock != null || primary != null;
    return [
      Text(
        '${progress.completionPercent}% of today’s plan'
        '${progress.participated
            ? ''
            : plan.hasTimed
            ? ' · Show up: ${progress.showUpMinutes} min'
            : ''}',
        style: const TextStyle(color: RealityTheme.muted),
      ),
      const SizedBox(height: 6),
      for (final a in plan.items)
        _todayRow(
          a,
          done[a.id] ?? 0,
          onTap: locked
              ? null
              : a.timed
              ? _record
              : (done[a.id] ?? 0) > 0
              ? null
              : () => _checkHabit(a),
        ),
      if (today?.legacy == true || data.settledDay(now))
        const Text('Paid · Entry locked'),
      if (today?.reason.isNotEmpty == true)
        Text('Absence recorded: ${today!.reason}'),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (data.clock == null)
            for (final a in plan.timedItems)
              if (a.id != primary?.id)
                FilledButton.tonalIcon(
                  key: ValueKey('clockIn:${a.id}'),
                  onPressed: locked ? null : () => _clockIn(a),
                  icon: const Icon(Icons.timer_outlined),
                  label: Text(Clock.button(a)),
                ),
          if (recordHere)
            OutlinedButton(
              key: const ValueKey('recordToday'),
              onPressed: locked ? null : _record,
              child: Text(today != null ? 'Update today' : 'Record today'),
            ),
          OutlinedButton(
            onPressed: locked || progress.targetMet || data.clock != null
                ? null
                : _lifeHappens,
            child: const Text('Life happens'),
          ),
        ],
      ),
    ];
  }

  Widget _streakLine() {
    final st = data.streakState(now);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          const Expanded(child: Text('Streak')),
          Flexible(
            child: Text(
              '${st.streak} days',
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          ShieldRow(shields: st.shields, max: StoryState.maxShields),
        ],
      ),
    );
  }

  /// One item on the Today panel. A habit is checked with one tap and stays
  /// checked; a timed activity opens "Record today".
  Widget _todayRow(Activity a, int value, {VoidCallback? onTap}) {
    final done = a.timed ? value >= a.minutes : value > 0;
    return Semantics(
      checked: a.timed ? null : value > 0,
      button: onTap != null,
      child: InkWell(
        key: ValueKey('today:${a.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(
                a.timed
                    ? activityIcon(a)
                    : done
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: done || a.timed
                    ? RealityTheme.accent
                    : RealityTheme.muted,
              ),
              const SizedBox(width: 14),
              Expanded(flex: 3, child: Text(a.name)),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    a.timed
                        ? '$value / ${a.minutes} min'
                        : done
                        ? 'Done'
                        : '',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: done ? RealityTheme.accent : null),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _workHistory() => panel('Your days', [
    if (data.work.isEmpty) const Text('Nothing recorded yet'),
    for (final e in [...data.work]..sort((a, b) => b.day.compareTo(a.day)))
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          data.progressFor(e).targetMet
              ? Icons.check_circle_outline
              : e.minutes == 0
              ? Icons.event_busy
              : Icons.timelapse,
        ),
        title: Text(
          '${e.day} · ${_daySummary(data, e)} · ${data.progressFor(e).state.label}',
        ),
        subtitle: Text(
          e.note.isNotEmpty
              ? e.note
              : e.reason.isNotEmpty
              ? e.reason
              : 'Effort recorded',
        ),
      ),
  ]);

  void _openTimeline() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: .8,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your saved Story timeline',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const SizedBox(height: 16),
            _scene(),
            _workHistory(),
          ],
        ),
      ),
    ),
  );

  /// The activity props to show, most important first.
  List<PropRequest> get _props {
    final c = propCatalog;
    if (c == null || !data.started) return const [];
    return [
      for (final p in RoomProps.visible(c, data, now))
        PropRequest(p.id, p.model, p.slot),
    ];
  }

  Widget _propsCard() {
    final c = propCatalog;
    if (c == null || !data.started) return const SizedBox.shrink();
    return FutureBuilder<HomeScene>(
      future: HomeScene.load(
        HomeScene.resolve(data.home ?? Homes.firstApartment),
      ),
      builder: (context, home) => RoomPropsCard(
        catalog: c,
        story: data,
        waiting: home.hasData
            ? HomeDressing.placeProps(home.data!, _props).waiting.length
            : 0,
        onManage: busy ? null : _manageProps,
      ),
    );
  }

  Future<void> _manageProps() async {
    final c = propCatalog;
    if (c == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .8,
        ),
        child: RoomPropsSheet(
          catalog: c,
          story: data,
          onToggle: (id, show) => _change(
            (s) => show ? s.propsHidden.remove(id) : s.propsHidden.add(id),
          ),
        ),
      ),
    );
  }

  Widget _scene() => HomeRoom(
    // Keyed so cards appearing above it never rebuild the 3D view.
    key: _roomKey,
    homeId: data.home ?? Homes.firstApartment,
    dream: data.dream,
    props: _props,
    playMoveIn: pendingMoveIn,
    onMoveInShown: () {
      if (mounted && pendingMoveIn) setState(() => pendingMoveIn = false);
    },
    avatar: AvatarModel.fromMap(data.avatar),
    customized: data.avatar != null,
    owned: data.owned.toSet(),
    activeSubscriptions: {
      for (final s in data.subscriptions)
        if (!s.paused) s.id,
    },
    freshFood: data.freshFood(now).toSet(),
    awayLabel: data.clock != null && pendingComingHome == null && !_clockSaving
        ? clockLine(data, now)
        : null,
    headingOut: pendingHeadingOut,
    onHeadingOutShown: () {
      if (mounted) setState(() => pendingHeadingOut = null);
    },
    comingHome: pendingComingHome,
    onComingHomeShown: () {
      if (!mounted) return;
      setState(() => pendingComingHome = null);
      final recap = _afterComingHome;
      _afterComingHome = null;
      if (recap != null) unawaited(recap());
    },
    bag: clockBag,
    commute: commuteFor(data),
    place: data.clockActivity?.place ?? clockPlace,
    workingAtHome:
        data.clock != null && data.clockActivity?.place == Place.home,
    arrival: switch (data.clockActivity) {
      final a? => Clock.arrived(a),
      null => null,
    },
    playDelivery: pendingDelivery,
    onDeliveryShown: () {
      if (mounted && pendingDelivery) setState(() => pendingDelivery = false);
    },
    onEdit: busy ? null : _avatar,
    reaction: reaction,
    event: reactionEvent,
    caption:
        reactionCaption ??
        (data.owned.contains('reward')
            ? 'A space you earned.'
            : data.owned.contains('workspace')
            ? 'Room to grow.'
            : null),
  );
  Widget shop() => ShopView(
    data: data,
    busy: busy,
    now: now,
    onBuyFood: _buyFood,
    onSubscribe: _subscribe,
    onCancel: _cancelSubscription,
    onBuyHome: _buy,
    onMove: _move,
  );

  Future<void> _move(HomeInfo home) async {
    if (!await confirmMove(context, data, home) || !mounted) return;
    final saved = await _change((s) => s.moveTo(now, home.id));
    if (saved && mounted) {
      setState(() {
        tab = 0;
        pendingMoveIn = true;
      });
    }
  }

  void _openInbox() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => InboxPage(
        data: () => data,
        onRead: (_) => _change((s) => s.markAllRead()),
        onPay: () => _change(
          (s) => s
            ..payRent(now)
            ..markAllRead(),
        ),
      ),
    ),
  ).then((_) => mounted ? setState(() {}) : null);

  void _openPast(PastStory p) {
    final s = p.story;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => FractionallySizedBox(
        heightFactor: .8,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              'Story #${p.number}',
              style: const TextStyle(color: RealityTheme.muted),
            ),
            Text(p.title, style: Theme.of(c).textTheme.titleLarge),
            const SizedBox(height: 12),
            line(
              'Dates',
              '${shortDate(s.startDate)} – ${shortDate(s.lastDate)}',
            ),
            line(
              'Finished what I set out to do',
              p.deliverableDone ? 'Yes' : 'Not yet',
            ),
            line('Progress', '${(p.progress * 100).round()}%'),
            line('Goals met', '${p.targetMet} / ${p.scheduled}'),
            line('Longest streak', '${s.longestStreak} days'),
            line('Net pay', dollars(p.netCents)),
            line('Home', Homes.byId(p.home)?.name ?? ''),
            if (p.raise) line('Raise', 'Earned'),
            const SizedBox(height: 12),
            for (final e in [...s.work]..sort((a, b) => b.day.compareTo(a.day)))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${e.day} · ${_daySummary(s, e)} · ${s.progressFor(e).state.label}',
                ),
                subtitle: e.note.isEmpty ? null : Text(e.note),
              ),
          ],
        ),
      ),
    );
  }

  /// Same "review, then confirm" pattern as the home items.
  Future<bool> _confirm({
    required String title,
    required List<String> lines,
    required String yes,
    String no = 'Not now',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(l),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(no),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ==
      true;

  /// Shown instead of a purchase the money doesn't cover yet (the first
  /// week, before any payday), so no one is offered a negative balance.
  Future<void> _notEnough(String name, int cents) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Not enough yet'),
      content: Text(
        '$name is ${dollars(cents)}. You have ${dollars(data.available)}.'
        '${data.started && !data.ended(now) ? '\nNext payday: ${shortDate(data.nextPayday)}.' : ''}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Done'),
        ),
      ],
    ),
  );

  Future<void> _buyFood(ShopItem item) async {
    if (item.cents > data.available) return _notEnough(item.name, item.cents);
    final ok = await _confirm(
      title: '${item.brand ?? item.name}, ${dollars(item.cents)}',
      lines: [
        if (item.brand != null) item.name,
        'From Checking. Available after: ${dollars(data.available - item.cents)}',
      ],
      yes: 'Buy',
    );
    if (!ok || !mounted) return;
    final saved = await _change((s) => s.buyFood(now, item.id));
    if (saved && mounted) {
      setState(() {
        tab = 0;
        pendingDelivery = item.arrival == FoodArrival.delivery;
      });
    }
  }

  Future<void> _subscribe(ShopItem item) async {
    if (item.cents > data.available) {
      return _notEnough(item.brand ?? item.name, item.cents);
    }
    final next = data.nextSubscriptionCharge;
    final ok = await _confirm(
      title: 'Subscribe to ${item.brand}?',
      lines: [
        '${dollars(item.cents)} now, then ${dollars(item.cents)} each payday${next == null ? '' : ' (next: ${shortDate(next)})'}.',
        'Not enough on payday? It pauses. No debt, Savings untouched.',
        'Cancel any time.',
      ],
      yes: 'Subscribe',
    );
    if (!ok || !mounted) return;
    final saved = await _change((s) => s.subscribe(now, item.id));
    if (saved && mounted) setState(() => tab = 0);
  }

  Future<void> _cancelSubscription(ShopItem item) async {
    final ok = await _confirm(
      title: 'Cancel ${item.brand}?',
      lines: const ['No more charges. This week is not refunded.'],
      yes: 'Cancel subscription',
      no: 'Keep it',
    );
    if (ok && mounted) {
      await _change((s) => s.cancelSubscription(now, item.id));
    }
  }

  /// Copy backup and Restore. First on Account before any Story, so a friend
  /// on a new phone finds it at once.
  Widget _backupPanel() => panel('Back up or move your Story', [
    const Text(
      'New phone? Copy a backup on the old one, then restore it here.',
      style: TextStyle(color: RealityTheme.muted),
    ),
    const SizedBox(height: 14),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          onPressed: _export,
          icon: const Icon(Icons.copy),
          label: const Text('Copy backup'),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : _restore,
          icon: const Icon(Icons.settings_backup_restore),
          label: const Text('Restore from backup'),
        ),
      ],
    ),
  ]);

  Widget account() => page([
    if (!data.started && data.history.isEmpty) _backupPanel(),
    panel('Checking', [
      Text(
        dollars(data.checking),
        style: Theme.of(context).textTheme.headlineLarge,
      ),
      line('Unpaid essentials', dollars(data.arrears)),
      line('Available', dollars(data.available)),
      if (data.arrears > 0 && data.checking > 0)
        OutlinedButton(
          onPressed: busy ? null : () => _change((s) => s.payArrears(now)),
          child: const Text('Pay unpaid essentials'),
        ),
      if (data.arrears > 0) const Text('No late fees · Savings protected'),
    ]),
    RentPanel(
      data: data,
      busy: busy,
      onPay: () => _change((s) => s.payRent(now)),
    ),
    panel('Payday', [
      if (!data.started)
        const Text('No active Story')
      else ...[
        line(
          data.ended(now) ? 'Final settlement' : 'Next payday',
          shortDate(data.nextPayday),
        ),
        line('Pending gross earnings', dollars(data.pendingGross)),
        line('Current game wage', '${dollars(data.wageOn(now))}/hour'),
        Text(
          'Weekly pay · Essentials: '
          '${dollars(StoryState.essentialsPerDay)} per plan day',
        ),
        if (data.rentApplies && data.homeInfo != null)
          Text(
            'Then ${data.homeInfo!.id == Homes.momsPlace ? 'contribution to Mom' : 'rent'}: '
            '${dollars(data.homeInfo!.weeklyRentCents)} / week',
          ),
        const SizedBox(height: 8),
        RaiseProgressLine(data: data, now: now),
      ],
      const SizedBox(height: 8),
      const Text('Simulated pay · CAD'),
      const SizedBox(height: 16),
      Text('Pay statements', style: Theme.of(context).textTheme.titleMedium),
      if (data.stubs.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('No pay statements yet'),
        ),
      for (final p in data.stubs.reversed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.receipt_long_outlined),
          title: Text('${p.payday} · ${dollars(p.net)} net'),
          subtitle: Text('${p.periodStart} – ${p.periodEnd}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _stub(p),
        ),
    ]),
    panel('Savings · ${data.reward}', [
      line('Saved', '${dollars(data.savings)} / ${dollars(data.goalCents)}'),
      LinearProgressIndicator(
        value: (data.savings / data.goalCents).clamp(0.0, 1.0),
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.tonal(
            onPressed: busy || data.available == 0
                ? null
                : () => _transfer(true),
            child: const Text('Move to savings'),
          ),
          OutlinedButton(
            onPressed: busy || data.savings == 0
                ? null
                : () => _transfer(false),
            child: const Text('Move to checking'),
          ),
        ],
      ),
    ]),
    SubscriptionsPanel(data: data, busy: busy, onCancel: _cancelSubscription),
    if (data.started)
      GettingTherePanel(
        data: data,
        busy: busy,
        onCommute: (c) => _change((s) => s.commuteName = c.name),
        onPlace: (a, p) => _change((s) => s.setPlace(a.id, p)),
      ),
    if (data.journeyStart != null)
      GoalPanel(data: data, now: now, busy: busy, onEdit: _editGoal),
    PastStoriesPanel(data: data, onOpen: _openPast),
    SpendingPanel(data: data),
    ReminderSettingsPanel(
      settings: _reminders,
      busy: busy,
      onEnable: _enableReminders,
      onChanged: (r) => _change((s) => s.reminders = r.toMap()),
    ),
    if (data.started || data.history.isNotEmpty) _backupPanel(),
    panel('Recent transactions', [
      if (data.ledger.isEmpty) const Text('No transactions yet'),
      for (final e in data.ledger.reversed.take(30))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(e.title),
          subtitle: Text(
            '${shortDate(DateTime.parse(e.day))} · '
            '${e.account == 'savings' ? 'Savings' : 'Checking'}',
          ),
          trailing: Text(
            e.cents == 0
                ? '—'
                : '${e.cents > 0 ? '+' : '−'}${dollars(e.cents.abs())}',
          ),
        ),
    ]),
    if (data.legacyDays.isNotEmpty || data.legacyStatement != null)
      panel('Previous version', [
        Text('${data.legacyDays.length} earlier check-ins kept.'),
        if (data.legacyStatement != null)
          line('Earlier gross statement', dollars(data.legacyStatement!)),
      ]),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreditsPage()),
        ),
        icon: const Icon(Icons.favorite_border),
        label: const Text('Credits'),
      ),
    ),
    panel('About', [
      line('Version', AppInfo.line),
      const Text(
        'Everything stays on your phone.',
        style: TextStyle(color: RealityTheme.muted),
      ),
      const SizedBox(height: 10),
      FilledButton.tonalIcon(
        key: const ValueKey('sendFeedback'),
        onPressed: () async {
          final shared = await FeedbackSender.send();
          if (!shared && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Feedback note copied')),
            );
          }
        },
        icon: const Icon(Icons.chat_bubble_outline),
        label: const Text('Send feedback'),
      ),
    ]),
  ]);

  Future<void> _editDream() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => DreamDialog(dream: data.dream, reward: data.dreamReward),
    );
    if (result == null || !mounted) return;
    await _change(
      (s) => s
        ..dream = result.$1
        ..dreamReward = result.$2,
    );
  }

  /// Edit the goal length (with a confirm), or a new goal once it's done.
  Future<void> _editGoal() async {
    if (data.journeyComplete(now)) return _newGoal();
    final result = await showDialog<(int, String?, String?)>(
      context: context,
      builder: (_) =>
          GoalDialog(months: data.goal, min: minGoalMonths(data, now)),
    );
    if (result == null || result.$1 == data.goal || !mounted) return;
    if (!await confirmGoalChange(context, data, result.$1) || !mounted) return;
    await _change((s) => s.setGoal(now, result.$1));
  }

  /// "What's next?": a new goal from today, with a new dream.
  Future<void> _newGoal() async {
    final result = await showDialog<(int, String?, String?)>(
      context: context,
      builder: (_) => GoalDialog(
        months: data.goal,
        newGoal: true,
        atTop: Homes.nextAfter(data.home ?? Homes.firstApartment) == null,
        dream: data.dream,
        reward: data.dreamReward,
      ),
    );
    if (result == null || !mounted) return;
    await _change((s) {
      s.newJourney(now, result.$1);
      s
        ..dream = result.$2 ?? s.dream
        ..dreamReward = result.$3 ?? s.dreamReward;
    });
  }

  Future<void> _begin({String? startHome, String? templateId}) async {
    final next = data.started && data.ended(now);
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => StorySetupDialog(
        askGoal: data.goalMonths == null,
        storyDays: Journey.storyDaysFor(data.goal),
        goalMonths: data.goalMonths,
        askStart: data.home == null && startHome == null,
        startHome: startHome,
        templateId: templateId,
        dream: data.dream,
        dreamReward: data.dreamReward,
        commute: data.commute,
        // The next Story starts from the last one's answers.
        initial: next
            ? {
                'title': data.title,
                'outcome': data.deliverable,
                'why': data.why,
                'activities': data.activities,
              }
            : null,
      ),
    );
    if (result == null || !mounted) return;
    await _change((s) {
      s
        ..dream = result['dream'] ?? s.dream
        ..dreamReward = result['dreamReward'] ?? s.dreamReward
        ..commuteName = result['commute'] ?? s.commuteName;
      next
          ? s.startNext(
              now,
              name: result['title'],
              outcome: result['outcome'],
              reason: result['why'],
              nextMonday: result['nextMonday'],
              activities: result['activities'],
              goalMonths: result['goalMonths'],
            )
          : s.begin(
              now,
              name: result['title'],
              outcome: result['outcome'],
              reason: result['why'],
              nextMonday: result['nextMonday'],
              startHome: result['startHome'],
              activities: result['activities'],
              goalMonths: result['goalMonths'],
            );
    });
  }

  Future<void> _record() async {
    final openedDay = dateKey(now);
    final previousEntry = data.entry(openedDay);
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => TodayDialog(
        plan: data.planOn(dateOnly(now)),
        done: data.doneIn(previousEntry),
        note: previousEntry?.note ?? '',
      ),
    );
    if (result == null || !mounted) return;
    final submittedAt = now;
    var earnedGross = 0;
    var earnedHours = 0.0;
    WorkEntry? savedEntry;
    final previousEvent = reactionEvent;
    final saved = await _change((s) {
      final previous = s.entry(openedDay);
      final previousGross = previous == null ? 0 : s.grossFor(previous);
      final previousHours = s.payFraction(previous) * 8;
      s.recordDay(
        submittedAt,
        result['items'],
        result['note'],
        previous?.reason ?? '',
        expectedDay: openedDay,
      );
      savedEntry = s.entry(openedDay)!;
      earnedGross = s.grossFor(savedEntry!) - previousGross;
      earnedHours = s.payFraction(savedEntry) * 8 - previousHours;
    }, at: submittedAt);
    if (!saved || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => DailyRecapDialog(
        progress: data.progressFor(savedEntry),
        summary: _daySummary(data, savedEntry!),
        welcomeBack: data.welcomeBack(savedEntry!.day),
        earnedGross: earnedGross,
        earnedHours: earnedHours,
        note: savedEntry!.note,
        avatar: AvatarModel.fromMap(data.avatar),
        reaction: reactionEvent > previousEvent
            ? reaction
            : AvatarReaction.neutral,
      ),
    );
  }

  /// Clock in: only the start time is saved; Home plays heading out.
  Future<void> _clockIn(Activity a) async {
    _clockSaving = true;
    final saved = await _change((s) => s.clockIn(now, a.id));
    _clockSaving = false;
    if (!mounted) return;
    if (!saved) return setState(() {});
    setState(() {
      clockBag = bagFor(a);
      // Played only where it can be seen.
      // At home there's no trip: the character stays and works.
      if (_roomShown && a.place.out) pendingHeadingOut = Clock.headingOut(a);
      clockPlace = a.place;
      _forgotAsked = false;
    });
  }

  /// Clock out at [end] (default now): the minutes go into the start day's
  /// total, Home plays coming home, then the usual recap.
  Future<void> _clockOut({DateTime? end}) async {
    final c = data.clock;
    if (c == null) return;
    final day = dateKey(c.start);
    final submittedAt = now;
    final activity = data.clockActivity;
    late ClockResult result;
    var earnedGross = 0;
    var earnedHours = 0.0;
    final previousEvent = reactionEvent;
    final saved = await _change((s) {
      final previous = s.entry(day);
      final previousGross = previous == null ? 0 : s.grossFor(previous);
      final previousHours = s.payFraction(previous) * 8;
      result = s.clockOut(submittedAt, end: end);
      final after = s.entry(day);
      if (after != null) {
        earnedGross = s.grossFor(after) - previousGross;
        earnedHours = s.payFraction(after) * 8 - previousHours;
      }
    }, at: submittedAt);
    if (!saved || !mounted) return;
    final notes = [
      if (result.locked) 'That day is settled, so the time couldn’t be added.',
      if (result.afterMidnight > 0)
        'Counted on the day you started, up to midnight.',
      if (result.capped) 'A day holds at most 1,440 minutes.',
    ];
    if (notes.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(notes.join(' '))));
    }
    if (result.locked) return;
    final entry = data.entry(day);
    if (entry == null) {
      if (_roomShown && activity?.place != Place.home) {
        setState(() {
          clockBag = bagFor(activity);
          clockPlace = activity?.place ?? Place.gym;
          pendingComingHome = Clock.back(result.added, place: clockPlace);
        });
      }
      return;
    }
    Future<void> recap() => showDialog<void>(
      context: context,
      builder: (_) => DailyRecapDialog(
        progress: data.progressFor(entry),
        summary: _daySummary(data, entry),
        welcomeBack: data.welcomeBack(entry.day),
        earnedGross: earnedGross,
        earnedHours: earnedHours,
        note: entry.note,
        avatar: AvatarModel.fromMap(data.avatar),
        reaction: reactionEvent > previousEvent
            ? reaction
            : AvatarReaction.neutral,
      ),
    );
    if (!_roomShown || activity?.place == Place.home) {
      // The room is scrolled away, or the work was at home (no trip):
      // straight to the recap.
      if (activity?.place == Place.home) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(Clock.back(result.added, place: Place.home))),
        );
      }
      await recap();
      return;
    }
    setState(() {
      clockBag = bagFor(activity);
      clockPlace = activity?.place ?? Place.gym;
      pendingComingHome = Clock.back(result.added, place: clockPlace);
      _afterComingHome = recap;
    });
  }

  Future<void> _cancelClock() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this session?'),
        content: const Text('Nothing is added for it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const ValueKey('clockCancelConfirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel session'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _change((s) => s.cancelClock());
  }

  /// Forgot to clock out: asked once per open, nothing credited until the
  /// user chooses.
  Future<void> _askForgot() async {
    if (repository == null || loadError != null || _forgotAsked) return;
    if (!data.clockForgot(now) || !mounted) return;
    _forgotAsked = true;
    final choice = await showDialog<ForgotChoice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ForgotClockDialog(story: data, now: now),
    );
    if (!mounted || data.clock == null) return;
    switch (choice) {
      case ForgotChoice.now:
        await _clockOut();
      case ForgotChoice.endTime:
        final end = await pickEndTime(context, data, now);
        if (end == null || !mounted) {
          _forgotAsked = false;
          return;
        }
        await _clockOut(end: end);
      case ForgotChoice.cancel:
        await _change((s) => s.cancelClock());
      case null:
        break;
    }
  }

  /// Checks one habit from the Today panel (saved at once).
  Future<void> _checkHabit(Activity a) async {
    final openedDay = dateKey(now);
    final submittedAt = now;
    await _change((s) {
      final old = s.entry(openedDay);
      s.recordDay(
        submittedAt,
        {...s.doneIn(old), a.id: 1},
        old?.note ?? '',
        old?.reason ?? '',
        expectedDay: openedDay,
      );
    }, at: submittedAt);
  }

  /// "Life happens": pause today, or just note the reason (the old Call In,
  /// which never changes pay).
  Future<void> _lifeHappens() async {
    final openedDay = dateKey(now);
    final today = data.entry(openedDay);
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (c) => LifeHappensDialog(
        pausesLeft: data.pausesLeft,
        maxPauses: StoryState.maxPauses,
        blocked: data.progressFor(today, dateOnly(now)).participated
            ? 'You already showed up today, so today counts. You can note it.'
            : null,
      ),
    );
    if (result == null || !mounted) return;
    final (reason, pause) = result;
    final submittedAt = now;
    if (pause) {
      await _change((s) {
        if (dateKey(submittedAt) != openedDay) {
          throw StateError(
            'The date changed. Reopen the form for today before saving.',
          );
        }
        s.pause(submittedAt, reason);
      }, at: submittedAt);
      return;
    }
    await _change((s) {
      final old = s.entry(openedDay);
      s.recordDay(
        submittedAt,
        s.doneIn(old),
        old?.note ?? '',
        reason,
        expectedDay: openedDay,
      );
    }, at: submittedAt);
  }

  Future<void> _avatar() async {
    final result = await Navigator.push<AvatarModel>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AvatarCreatorPage(initial: AvatarModel.fromMap(data.avatar)),
      ),
    );
    if (result == null || !mounted) return;
    await _change((s) => s.avatar = result.toMap());
  }

  Future<void> _buy(String id) async {
    final p = StoryState.products[id]!;
    if (id != 'reward' && p.$2 > data.available) return _notEnough(p.$1, p.$2);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Buy ${p.$1}?'),
        content: Text(
          '${dollars(p.$2)} will leave ${id == 'reward' ? 'Savings' : 'Checking'}. It’s yours to keep, no refunds.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep saving'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Buy'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final saved = await _change((s) => s.buy(now, id));
      if (saved && mounted) setState(() => tab = 0);
    }
  }

  Future<void> _transfer(bool toSavings) async {
    final cents = await showDialog<int>(
      context: context,
      builder: (_) =>
          TransferDialog(maximum: toSavings ? data.available : data.savings),
    );
    if (cents != null && mounted) {
      await _change((s) => s.transfer(now, cents, toSavings: toSavings));
    }
  }

  void _stub(PayStub p) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: RealityTheme.background,
    constraints: const BoxConstraints(maxWidth: 780),
    builder: (c) => FractionallySizedBox(
      heightFactor: .94,
      child: PayStatementSheet(
        stub: p,
        history: List.of(data.stubs),
        raiseWage: switch (raiseOn(data, p.payday)) {
          final r? => wageAfter(data, r),
          null => null,
        },
      ),
    ),
  );

  Future<void> _export() async {
    await Clipboard.setData(
      ClipboardData(
        text: const JsonEncoder.withIndent('  ').convert(data.toMap()),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup copied. It includes your private work notes.'),
        ),
      );
    }
  }

  /// Paste → validate → preview → confirm → one write + flush. Also offered
  /// on the load-error screen, where the unreadable save is kept raw.
  Future<void> _restore() async {
    final backup = await showDialog<StoryState>(
      context: context,
      builder: (_) => RestoreBackupDialog(now: now),
    );
    if (backup == null || !mounted) return;
    final unreadable = loadError != null || repository == null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) =>
          RestoreConfirmDialog(backup: backup, unreadableSave: unreadable),
    );
    if (confirmed != true || !mounted || busy) return;
    setState(() => busy = true);
    var restored = false;
    try {
      final at = now;
      if (unreadable) {
        final box = Hive.box<dynamic>(widget.boxName);
        await StoryRepository.writeRestore(box, at, backup);
        restored = true;
        repository = StoryRepository(box);
        loadError = null;
      } else {
        await repository!.restore(at, backup);
        restored = true;
      }
    } catch (_) {
      // Failure copy only; raw errors are never shown.
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          reaction = AvatarReaction.neutral;
          reactionCaption = null;
        });
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          restored
              ? 'Backup restored.'
              : 'Not restored. Your current save is unchanged.',
        ),
      ),
    );
  }

  void _about() => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('About MyReality'),
      content: const SingleChildScrollView(
        child: Text(
          'Pick a goal of 1 to 12 months. Steady effort reaches the house by the end of it.\n\n'
          'A goal is made of Stories. Each Story is a 3‑week chapter (a 1‑month goal is one 4‑week Story) built from your own plan: timed activities and daily habits.\n\n'
          'Record real effort and your character gets paid every week. The money is virtual, with 2026 Ontario tax estimates.\n\n'
          'Pay covers essentials and rent. The rest is for food, subscriptions, things for your room and better homes. Steady weeks earn raises. Your home, money and things carry over between Stories.\n\n'
          'Everything stays on your phone.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

/// "45 min · 3/4 habits", for lists and the recap.
String _daySummary(StoryState s, WorkEntry e) {
  final plan = s.planOn(DateTime.parse(e.day));
  final done = s.doneIn(e);
  return [
    if (plan.hasTimed || plan.isEmpty) '${e.minutes} min',
    if (plan.habitItems.isNotEmpty)
      '${plan.habitsDone(done)}/${plan.habitItems.length} habits',
  ].join(' · ');
}

class StorySetupDialog extends StatefulWidget {
  const StorySetupDialog({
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

  /// First Story only: ask where the story starts.
  final bool askStart;

  /// No goal length yet: ask how long the goal is (next to the dream).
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
  State<StorySetupDialog> createState() => _StorySetupDialogState();
}

class _StorySetupDialogState extends State<StorySetupDialog> {
  final form = GlobalKey<FormState>();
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

  int get _storyDays =>
      widget.askGoal ? Journey.storyDaysFor(goalMonths) : widget.storyDays;
  int get _weeks => _storyDays ~/ 7;
  @override
  void dispose() {
    title.dispose();
    outcome.dispose();
    why.dispose();
    dream.dispose();
    reward.dispose();
    super.dispose();
  }

  String get _rules => setupRulesLine(
    goalMonths: widget.askGoal ? goalMonths : widget.goalMonths,
    storyDays: _storyDays,
    plan: plan,
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    // Title and form scroll together so large text fits short screens.
    scrollable: true,
    title: Text(
      widget.initial != null
          ? 'Your next $_weeks-week Story'
          : 'Your $_weeks-week Story',
    ),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.askStart) ...[
            StartHomeChooser(
              value: startHome,
              onChanged: (v) => setState(() => startHome = v),
            ),
            const SizedBox(height: 8),
          ],
          TextFormField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Story name'),
            maxLength: 100,
            validator: (v) => v!.trim().isEmpty ? 'Name your Story' : null,
          ),
          TextFormField(
            controller: outcome,
            decoration: const InputDecoration(
              labelText: 'What will you finish?',
            ),
            maxLength: 200,
            // Wraps, so a longer answer is readable.
            minLines: 1,
            maxLines: 3,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.next,
            validator: (v) =>
                v!.trim().isEmpty ? 'Say what you want to finish' : null,
          ),
          PlanEditor(
            plan: plan,
            onChanged: (v) => setState(() {
              plan = v;
              planError = null;
            }),
          ),
          if (planError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                planError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (plan.any((a) => a.timed && a.place.out)) ...[
            const SizedBox(height: 12),
            CommutePicker(
              value: commute,
              onChanged: (v) => setState(() => commute = v),
            ),
          ],
          const SizedBox(height: 8),
          if (widget.askGoal) ...[
            GoalLengthPicker(
              months: goalMonths,
              onChanged: (v) => setState(() => goalMonths = v),
            ),
            const SizedBox(height: 12),
          ],
          DreamFields(dream: dream, reward: reward),
          TextFormField(
            controller: why,
            decoration: const InputDecoration(
              labelText: 'Why this matters (optional)',
            ),
            maxLength: 400,
            maxLines: 2,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Start next Monday'),
            subtitle: const Text('Off: start today'),
            value: nextMonday,
            onChanged: (v) => setState(() => nextMonday = v),
          ),
          Text(_rules),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          String? problem;
          try {
            StoryState.validatePlan(plan);
          } on ArgumentError catch (e) {
            problem = '${e.message}';
          }
          setState(() => planError = problem);
          if (form.currentState!.validate() && problem == null) {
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
          }
        },
        child: const Text('Start my Story'),
      ),
    ],
  );
}

class TransferDialog extends StatefulWidget {
  final int maximum;
  const TransferDialog({super.key, required this.maximum});
  @override
  State<TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<TransferDialog> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController();
  int? parse(String value) {
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value.trim())) return null;
    return (double.parse(value) * 100).round();
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Move your money'),
    content: Form(
      key: form,
      child: TextFormField(
        controller: amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Amount in dollars',
          helperText: 'Available: ${dollars(widget.maximum)}',
        ),
        validator: (v) {
          final n = parse(v ?? '');
          return n == null || n <= 0 || n > widget.maximum
              ? 'Enter an amount within your balance'
              : null;
        },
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
            Navigator.pop(context, parse(amount.text));
          }
        },
        child: const Text('Transfer'),
      ),
    ],
  );
}

class RestoreBackupDialog extends StatefulWidget {
  const RestoreBackupDialog({super.key, required this.now});
  final DateTime now;
  @override
  State<RestoreBackupDialog> createState() => _RestoreBackupDialogState();
}

class _RestoreBackupDialogState extends State<RestoreBackupDialog> {
  final text = TextEditingController();
  String? error;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    setState(() {
      text.text = data!.text!;
      error = null;
    });
  }

  void _check() {
    try {
      Navigator.pop(context, parseBackup(text.text, widget.now));
    } on BackupException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Restore from backup'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Paste the text from Copy backup.'),
        const SizedBox(height: 12),
        TextField(
          controller: text,
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          style: Theme.of(context).textTheme.bodySmall,
          decoration: InputDecoration(
            labelText: 'Backup text',
            errorText: error,
            errorMaxLines: 4,
          ),
          onChanged: (_) {
            if (error != null) setState(() => error = null);
          },
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: _paste,
          icon: const Icon(Icons.content_paste),
          label: const Text('Paste'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _check, child: const Text('Check backup')),
    ],
  );
}

class RestoreConfirmDialog extends StatelessWidget {
  const RestoreConfirmDialog({
    super.key,
    required this.backup,
    this.unreadableSave = false,
  });
  final StoryState backup;
  final bool unreadableSave;

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Flexible(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final full = DateFormat('MMM d, y');
    return AlertDialog(
      scrollable: true,
      title: const Text('Replace current Story?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row('Story', backup.title),
          _row(
            'Dates',
            backup.started
                ? '${full.format(backup.startDate)} – ${full.format(backup.lastDate)}'
                : 'Not started',
          ),
          _row('Days recorded', '${backup.work.length}'),
          _row('Savings', dollars(backup.savings)),
          const SizedBox(height: 12),
          Text(
            unreadableSave
                ? 'The unreadable save is kept as a copy on this device.'
                : 'Your current save is kept as a copy on this device.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Replace'),
        ),
      ],
    );
  }
}

/// The setup dialog's summary: "3-month goal, made of 3-week Stories · Plan
/// days Mon–Fri" and the Story reward.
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
