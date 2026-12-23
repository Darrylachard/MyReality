import 'support/first_run.dart';
// Narrow-screen and large-text regression matrix for the November 9 redesign.
//
// Renders every active screen (onboarding, active Home, ended Home, Shop,
// Account, work form, avatar editor) plus every dialog and sheet (about,
// timeline, absence reason, daily recap, purchase confirmation, pay statement,
// savings transfer, backup restore and its confirmation, and the load-error
// screen) across small phones, common phones,
// landscape, enlarged text and reduced motion. A RenderFlex overflow or any
// other layout exception fails the test and names the screen and setting.
//
// Uses an in-memory Hive box and fixed clocks only. It never opens the real
// account box on disk and never touches the device clock.
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:projects/Avatar/avatar_creation_page.dart';
import 'package:projects/Avatar/avatar_model.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/daily_recap_dialog.dart';
import 'package:projects/prototype/debug_fixtures.dart';
import 'package:projects/prototype/pay_statement_sheet.dart';
import 'package:projects/prototype/plan_views.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/tour_page.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/story_state.dart';

class _Case {
  const _Case(this.width, this.height, this.textScale, {this.reduced = false});
  final double width;
  final double height;
  final double textScale;
  final bool reduced;
  @override
  String toString() =>
      '${width.toInt()}x${height.toInt()} @ ${textScale}x'
      '${reduced ? ' reduced motion' : ''}';
}

const _cases = [
  _Case(320, 568, 1.0), // iPhone SE (1st gen) / small Android
  _Case(320, 640, 2.0),
  _Case(360, 800, 1.3), // common Android
  _Case(390, 844, 2.0, reduced: true),
  _Case(412, 915, 1.5),
  _Case(640, 360, 1.5), // landscape phone
];

/// Active Story: started Monday Nov 2, a full first week recorded, viewed on
/// Monday Nov 9 so the first payroll settles on load and today is empty.
Map<String, dynamic> _activeStory() {
  final start = DateTime(2026, 11, 2);
  final s = StoryState()
    ..begin(
      start,
      name: 'Build my app',
      outcome: 'Working prototype',
      reason: 'Learn',
      minutes: 120,
      nextMonday: false,
    );
  for (var i = 0; i < 5; i++) {
    s.record(
      addDays(start, i),
      [120, 60, 15, 130, 90][i],
      'Day ${i + 1}: refined the home screen and fixed a layout issue',
      '',
    );
  }
  s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
  return s.toMap();
}

/// Ended Story with every weekday recorded, payroll settled and one purchase,
/// viewed a week after the final settlement.
Map<String, dynamic> _endedStory() {
  final start = DateTime(2026, 10, 12);
  final s = StoryState()
    ..begin(
      start,
      name: 'Ship the friend-test build of MyReality',
      outcome: 'Installable Android build',
      reason: 'Consistency',
      minutes: 120,
      nextMonday: false,
    );
  for (var i = 0; i < 21; i++) {
    final d = addDays(start, i);
    if (s.scheduled(d)) s.record(d, 120, 'Recorded session', '');
  }
  s.deliverableDone = true;
  s.settle(DateTime(2026, 11, 2));
  if (s.available >= StoryState.products['plant']!.$2) {
    s.buy(DateTime(2026, 11, 2), 'plant');
  }
  s.avatar = AvatarModel(hairStyle: 'short', glasses: 'round').toMap();
  return s.toMap();
}

/// Active Story with two subscriptions that paused on the second payday (no
/// work that week, everything moved to Savings) and a takeout on payday 1.
/// Viewed on payday 2, Monday Nov 16.
Map<String, dynamic> _shopStory() {
  final start = DateTime(2026, 11, 2);
  final s = StoryState()
    ..begin(
      start,
      name: 'Build my app',
      outcome: 'Working prototype',
      reason: '',
      minutes: 120,
      nextMonday: false,
    );
  for (var i = 0; i < 5; i++) {
    s.record(addDays(start, i), 120, 'Session', '');
  }
  final payday = DateTime(2026, 11, 9);
  s.settle(payday);
  s.subscribe(payday, 'streaming');
  s.subscribe(payday, 'gym');
  s.buyFood(payday, 'takeout');
  s.transfer(payday, s.available, toSavings: true);
  s.settle(DateTime(2026, 11, 16));
  return s.toMap();
}

void main() {
  setUp(() async {
    await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
  });
  tearDown(() async {
    await Hive.close();
  });

  Future<List<String>> pumpCase(
    WidgetTester tester,
    _Case c,
    Widget home,
    String screen,
  ) async {
    tester.view.physicalSize = Size(c.width, c.height);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(c.textScale),
            disableAnimations: c.reduced,
          ),
          child: child!,
        ),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
    final failures = <String>[];
    void check(String where) {
      final error = tester.takeException();
      if (error != null) {
        failures.add('$where — $c: ${error.toString().split('\n').first}');
      }
    }

    check(screen);
    return failures;
  }

  /// Scrolls the Shop list back up to its section chips and picks [section].
  Future<void> showSection(WidgetTester tester, String section) async {
    final chip = find.widgetWithText(ChoiceChip, section);
    await tester.scrollUntilVisible(
      chip,
      -300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('shop')),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 100,
    );
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  /// Scrolls the current tab's list to the end in steps, checking each
  /// viewport, so lazily built ListView children are laid out too.
  Future<void> scrollThrough(
    WidgetTester tester,
    void Function(String) check,
    String where, {
    Finder? scrollable,
  }) async {
    final list = scrollable ?? find.byType(Scrollable).first;
    if (list.evaluate().isEmpty) return;
    for (var i = 0; i < 12; i++) {
      await tester.drag(list, const Offset(0, -300), warnIfMissed: false);
      await tester.pumpAndSettle();
      check('$where (scrolled)');
    }
  }

  Future<List<String>> runPrototype(
    WidgetTester tester,
    _Case c,
    String label,
    Map<String, dynamic>? story,
    DateTime now, {
    bool openWorkForm = false,
  }) async {
    final box = Hive.box<dynamic>('account');
    await box.clear();
    if (story != null) await box.put(StoryRepository.key, story);
    final failures = await pumpCase(
      tester,
      c,
      PrototypePage(now: () => now),
      '$label Home',
    );
    void check(String where) {
      final error = tester.takeException();
      if (error != null) {
        failures.add('$where — $c: ${error.toString().split('\n').first}');
      }
    }

    await scrollThrough(tester, check, '$label Home');
    final dialogScroll = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Scrollable),
    );
    if (story == null) {
      final setupScroll = find.descendant(
        of: find.byType(StorySetupFlow),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('introSkip')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await walkFirstRun(
        tester,
        start: false,
        onStep: (step) async {
          check('$label Story setup $step');
          await scrollThrough(
            tester,
            check,
            '$label Story setup $step',
            scrollable: setupScroll.first,
          );
        },
      );
      Navigator.of(tester.element(find.byType(StorySetupFlow))).pop();
      await tester.pumpAndSettle();
    }
    if (openWorkForm) {
      final button = find.text('Record today');
      await tester.scrollUntilVisible(
        button,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      check('$label work form');
      await scrollThrough(
        tester,
        check,
        '$label work form',
        scrollable: dialogScroll.first,
      );
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pumpAndSettle();
    }
    for (final tab in ['Shop', 'Account']) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab),
        ),
      );
      await tester.pumpAndSettle();
      check('$label $tab');
      await scrollThrough(tester, check, '$label $tab');
      if (tab != 'Shop') continue;
      for (final section in [
        'Subscriptions',
        'Home items',
        'Homes',
        'Food & treats',
      ]) {
        await showSection(tester, section);
        check('$label Shop $section');
        await scrollThrough(tester, check, '$label Shop $section');
      }
    }
    await tester.pumpWidget(const SizedBox());
    return failures;
  }

  testWidgets('redesigned screens lay out on narrow phones and large text', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final active = _activeStory();
    final ended = _endedStory();
    final failures = <String>[];
    for (final c in _cases) {
      failures.addAll(
        await runPrototype(
          tester,
          c,
          'Onboarding',
          null,
          DateTime(2026, 11, 9),
        ),
      );
      failures.addAll(
        await runPrototype(
          tester,
          c,
          'Active',
          active,
          DateTime(2026, 11, 9),
          openWorkForm: true,
        ),
      );
      failures.addAll(
        await runPrototype(tester, c, 'Ended', ended, DateTime(2026, 11, 9)),
      );
      failures.addAll(
        await runPrototype(
          tester,
          c,
          'Paused subscriptions',
          _shopStory(),
          DateTime(2026, 11, 16),
        ),
      );
      failures.addAll(
        await pumpCase(
          tester,
          c,
          AvatarCreatorPage(
            initial: AvatarModel(
              hairStyle: 'short',
              outfit: 'jacket',
              glasses: 'round',
            ),
          ),
          'Avatar editor',
        ),
      );
      void checkEditor(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      // Visit every editor tab, not just the default Hair tab.
      final editorScroll = find
          .byWidgetPredicate(
            (w) =>
                w is Scrollable &&
                axisDirectionToAxis(w.axisDirection) == Axis.vertical,
          )
          .first;
      for (final tab in ['Hair', 'Skin & shape', 'Clothing', 'Details']) {
        final chip = find.widgetWithText(ChoiceChip, tab);
        await tester.scrollUntilVisible(chip, -200, scrollable: editorScroll);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        checkEditor('Avatar editor $tab');
        for (var i = 0; i < 8; i++) {
          await tester.drag(
            editorScroll,
            const Offset(0, -300),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          checkEditor('Avatar editor $tab (scrolled)');
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  /// Scrolls the page list back to the top, then down until [target] shows.
  Future<void> reveal(WidgetTester tester, Finder target) async {
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 3; i++) {
      await tester.fling(list, const Offset(0, 3000), 5000);
      await tester.pumpAndSettle();
    }
    for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
      await tester.drag(list, const Offset(0, -200), warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(target, findsWidgets);
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
  }

  Finder inside(Type parent) => find.descendant(
    of: find.byType(parent),
    matching: find.byType(Scrollable),
  );

  /// Opens the restore dialog (empty, with its error, then pasted) and the
  /// confirmation preview, then cancels. Nothing is written. Expects the
  /// "Restore from backup" button to be on screen or in the page list.
  Future<List<String>> checkRestore(
    WidgetTester tester,
    _Case c,
    String label,
    Map<String, dynamic> backup,
    void Function(String) check, {
    bool onErrorScreen = false,
  }) async {
    final failures = <String>[];
    Future<void> scrollIn(String where) async {
      final s = inside(AlertDialog);
      if (s.evaluate().isEmpty) return;
      await scrollThrough(tester, check, where, scrollable: s.first);
    }

    final open = find.text('Restore from backup');
    if (!onErrorScreen) {
      // The Account list ends with the backup buttons, below up to 30
      // transactions, so scroll to it rather than using [reveal]'s budget.
      await tester.scrollUntilVisible(
        open,
        300,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 300,
      );
    }
    await tester.ensureVisible(open.first);
    await tester.pumpAndSettle();
    await tester.tap(open.first);
    await tester.pumpAndSettle();
    check('$label restore dialog');
    await tester.tap(find.text('Check backup'));
    await tester.pumpAndSettle();
    check('$label restore dialog (error shown)');
    if (find.text('Paste your backup text first.').evaluate().isEmpty) {
      failures.add('$label restore — $c: empty-paste error did not show');
    }
    await scrollIn('$label restore dialog');
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      const JsonEncoder.withIndent('  ').convert(backup),
    );
    await tester.pumpAndSettle();
    check('$label restore dialog (pasted)');
    final checkButton = find.text('Check backup');
    await tester.ensureVisible(checkButton);
    await tester.pumpAndSettle();
    await tester.tap(checkButton);
    await tester.pumpAndSettle();
    if (find.text('Replace current Story?').evaluate().isEmpty) {
      failures.add('$label restore — $c: confirmation did not open');
      return failures;
    }
    check('$label restore confirmation');
    await scrollIn('$label restore confirmation');
    final cancel = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Cancel'),
    );
    await tester.ensureVisible(cancel);
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    check('$label after restore cancelled');
    return failures;
  }

  // Which home-item dialogs runOverlays has opened.
  final purchaseDialogs = <String>{};

  /// Opens every dialog and sheet reachable from [story] and checks each one,
  /// scrolled through. Nothing is bought; the only save is one work entry in
  /// the in-memory box (needed to reach the daily recap).
  Future<List<String>> runOverlays(
    WidgetTester tester,
    _Case c,
    String label,
    Map<String, dynamic> story,
    DateTime now, {
    required bool active,
  }) async {
    final box = Hive.box<dynamic>('account');
    await box.clear();
    await box.put(StoryRepository.key, story);
    final failures = await pumpCase(
      tester,
      c,
      PrototypePage(now: () => now),
      '$label Home',
    );
    void check(String where) {
      final error = tester.takeException();
      if (error != null) {
        failures.add('$where — $c: ${error.toString().split('\n').first}');
      }
    }

    Future<void> scrollIn(Finder scrollable, String where) async {
      if (scrollable.evaluate().isEmpty) return;
      await scrollThrough(tester, check, where, scrollable: scrollable.first);
    }

    Future<void> closeTop(Finder within) async {
      Navigator.of(tester.element(within.first)).pop();
      await tester.pumpAndSettle();
      check('$label after closing');
    }

    // About dialog.
    await tester.tap(find.byTooltip('About MyReality'));
    await tester.pumpAndSettle();
    check('$label about dialog');
    await scrollIn(inside(AlertDialog), '$label about dialog');
    await closeTop(find.byType(AlertDialog));

    // History / timeline sheet.
    await reveal(tester, find.text('View History'));
    await tester.tap(find.text('View History'));
    await tester.pumpAndSettle();
    check('$label timeline sheet');
    await scrollIn(inside(BottomSheet), '$label timeline sheet');
    await closeTop(find.text('Your saved Story timeline'));

    if (active) {
      // Life happens dialog (pause or note a reason).
      await reveal(tester, find.text('Life happens'));
      await tester.tap(find.text('Life happens'));
      await tester.pumpAndSettle();
      check('$label absence reason dialog');
      await scrollIn(inside(AlertDialog), '$label absence reason dialog');
      await closeTop(find.byType(AlertDialog));

      // Daily recap after saving work. Over target, with a note, so every
      // optional line of the recap shows.
      await reveal(tester, find.text('Record today'));
      await tester.tap(find.text('Record today'));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(fields.at(0), '150');
      await tester.enterText(
        fields.at(1),
        'Fixed the dashboard layout on small phones and tidied the copy',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'), warnIfMissed: false);
      await tester.pumpAndSettle();
      if (find.byType(DailyRecapDialog).evaluate().isEmpty) {
        failures.add('$label daily recap — $c: recap did not open');
      } else {
        check('$label daily recap');
        await scrollIn(inside(DailyRecapDialog), '$label daily recap');
        await closeTop(find.byType(DailyRecapDialog));
      }
    }

    // Shop confirmations, each cancelled; nothing is bought.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Shop'),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> openAndCancel(
      String section,
      String button,
      String where,
    ) async {
      await showSection(tester, section);
      final enabled = find.ancestor(
        of: find.text(button),
        matching: find.byWidgetPredicate(
          (w) => w is ButtonStyleButton && w.onPressed != null,
        ),
      );
      if (enabled.evaluate().isEmpty) return; // e.g. ended Story
      await tester.ensureVisible(enabled.first);
      await tester.pumpAndSettle();
      await tester.tap(enabled.first);
      await tester.pumpAndSettle();
      check('$label $where');
      await scrollIn(inside(AlertDialog), '$label $where');
      await closeTop(find.byType(AlertDialog));
    }

    await openAndCancel('Food & treats', 'Buy', 'food purchase confirmation');
    await openAndCancel('Subscriptions', 'Subscribe', 'subscribe confirmation');
    await openAndCancel('Subscriptions', 'Cancel', 'cancel subscription');
    await showSection(tester, 'Home items');
    final review = find.text('Review purchase');
    if (review.evaluate().isEmpty) {
      await reveal(tester, review);
    }
    await tester.ensureVisible(review.first);
    await tester.pumpAndSettle();
    await tester.tap(review.first);
    await tester.pumpAndSettle();
    check('$label purchase confirmation');
    await scrollIn(inside(AlertDialog), '$label purchase confirmation');
    // Confirmation when the money covers it, otherwise "Not enough yet".
    final short = find.text('Not enough yet').evaluate().isNotEmpty;
    purchaseDialogs.add(short ? 'not enough' : 'confirm');
    await tester.tap(find.text(short ? 'Done' : 'Keep saving'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    // Pay statement sheet and savings transfer dialog.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Account'),
      ),
    );
    await tester.pumpAndSettle();
    final stub = find.byIcon(Icons.receipt_long_outlined);
    await reveal(tester, stub);
    await tester.tap(stub.first);
    await tester.pumpAndSettle();
    check('$label pay statement');
    await scrollIn(inside(PayStatementSheet), '$label pay statement');
    await closeTop(find.byType(PayStatementSheet));

    Finder enabledButton(String text) => find.ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate(
        (w) => w is ButtonStyleButton && w.onPressed != null,
      ),
    );
    var move = enabledButton('Move to savings');
    await reveal(tester, find.text('Move to savings'));
    if (move.evaluate().isEmpty) move = enabledButton('Move to checking');
    if (move.evaluate().isEmpty) {
      failures.add('$label transfer — $c: both transfer buttons disabled');
    } else {
      await tester.tap(move.first);
      await tester.pumpAndSettle();
      check('$label transfer dialog');
      // Submit empty so the validation message shows too.
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();
      check('$label transfer dialog (error shown)');
      await scrollIn(inside(AlertDialog), '$label transfer dialog');
      await closeTop(find.byType(AlertDialog));
    }

    failures.addAll(await checkRestore(tester, c, label, story, check));

    await tester.pumpWidget(const SizedBox());
    return failures;
  }

  testWidgets('dialogs and sheets lay out on narrow phones and large text', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final active = _activeStory();
    final ended = _endedStory();
    final failures = <String>[];
    purchaseDialogs.clear();
    for (final c in _cases) {
      failures.addAll(
        await runOverlays(
          tester,
          c,
          'Active',
          active,
          DateTime(2026, 11, 9),
          active: true,
        ),
      );
      failures.addAll(
        await runOverlays(
          tester,
          c,
          'Paused subscriptions',
          _shopStory(),
          DateTime(2026, 11, 16),
          active: false,
        ),
      );
      failures.addAll(
        await runOverlays(
          tester,
          c,
          'Ended',
          ended,
          DateTime(2026, 11, 9),
          active: false,
        ),
      );
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
    // Both purchase dialogs were laid out, not just one of them.
    expect(purchaseDialogs, {'confirm', 'not enough'});
  });

  testWidgets('housing screens lay out (homes, move, inbox, rent, past)', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    for (final c in _cases) {
      for (final name in ['ready', 'hold', 'reminders', 'in_house']) {
        final fixture = debugFixture(name)!;
        final box = Hive.box<dynamic>('account');
        await box.clear();
        await box.put(StoryRepository.key, fixture.story.toMap());
        failures.addAll(
          await pumpCase(
            tester,
            c,
            PrototypePage(now: () => fixture.now),
            '$name Home',
          ),
        );
        void check(String where) {
          final error = tester.takeException();
          if (error != null) {
            failures.add('$where — $c: ${error.toString().split('\n').first}');
          }
        }

        await scrollThrough(tester, check, '$name Home');
        final startNext = find.byKey(const ValueKey('startNext'));
        if (name == 'ready') {
          await reveal(tester, startNext);
          await tester.tap(startNext);
          await tester.pumpAndSettle();
          check('$name next Story setup');
          await finishSetup(
            tester,
            start: false,
            onStep: (step) async {
              check('$name next Story setup $step');
              await scrollThrough(
                tester,
                check,
                '$name next Story setup $step',
                scrollable: inside(StorySetupFlow).first,
              );
            },
          );
          Navigator.of(tester.element(find.byType(StorySetupFlow))).pop();
          await tester.pumpAndSettle();
        }

        // Shop → Homes, and the move confirm sheet when a move is possible.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Shop'),
          ),
        );
        await tester.pumpAndSettle();
        await showSection(tester, 'Homes');
        check('$name Shop Homes');
        await scrollThrough(tester, check, '$name Shop Homes');
        final move = find.ancestor(
          of: find.text('Move'),
          matching: find.byWidgetPredicate(
            (w) => w is ButtonStyleButton && w.onPressed != null,
          ),
        );
        if (name == 'ready' && move.evaluate().isEmpty) {
          failures.add('$name — $c: Move button not enabled');
        }
        if (move.evaluate().isNotEmpty) {
          await tester.ensureVisible(move.first);
          await tester.pumpAndSettle();
          await tester.tap(move.first);
          await tester.pumpAndSettle();
          check('$name move confirm');
          await scrollThrough(
            tester,
            check,
            '$name move confirm',
            scrollable: find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tester.tap(find.text('Not now').last, warnIfMissed: false);
          await tester.pumpAndSettle();
        }

        // Inbox.
        await tester.tap(find.byKey(const ValueKey('inbox')));
        await tester.pumpAndSettle();
        check('$name inbox');
        if (find.byType(Scrollable).evaluate().isNotEmpty) {
          await scrollThrough(tester, check, '$name inbox');
        }
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Account: rent panel and past Stories.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Account'),
          ),
        );
        await tester.pumpAndSettle();
        check('$name Account');
        await scrollThrough(tester, check, '$name Account');
        final past = find.text('Ship my portfolio site');
        if (name != 'ready') {
          for (var k = 0; k < 4; k++) {
            await tester.fling(
              find.byType(Scrollable).first,
              const Offset(0, 3000),
              5000,
            );
            await tester.pumpAndSettle();
          }
          await tester.scrollUntilVisible(
            past,
            300,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 200,
          );
          await tester.pumpAndSettle();
          await tester.tap(past.first);
          await tester.pumpAndSettle();
          check('$name past Story');
          await scrollThrough(
            tester,
            check,
            '$name past Story',
            scrollable: find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('load-error screen and its restore dialogs lay out', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backup = _activeStory();
    final failures = <String>[];
    for (final c in _cases) {
      final box = Hive.box<dynamic>('account');
      await box.clear();
      await box.put(StoryRepository.key, {'version': 999, 'note': 'Keep me'});
      failures.addAll(
        await pumpCase(
          tester,
          c,
          PrototypePage(now: () => DateTime(2026, 11, 9)),
          'Load error',
        ),
      );
      void check(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      if (find.textContaining('could not be loaded').evaluate().isEmpty) {
        failures.add('Load error — $c: error screen did not show');
      }
      failures.addAll(
        await checkRestore(
          tester,
          c,
          'Load error',
          backup,
          check,
          onErrorScreen: true,
        ),
      );
      await tester.pumpWidget(const SizedBox());
      expect(box.get(StoryRepository.key), {
        'version': 999,
        'note': 'Keep me',
      }, reason: 'Cancelling a restore must not write');
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('activities, habits and onboarding lay out (session 11)', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    for (final c in _cases) {
      void check(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      Future<void> scrollDialog(String where) async {
        final list = find.descendant(
          of: find.byType(AlertDialog).last,
          matching: find.byType(Scrollable),
        );
        if (list.evaluate().isEmpty) return;
        for (var i = 0; i < 8; i++) {
          await tester.drag(
            list.first,
            const Offset(0, -300),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          check('$where (scrolled)');
        }
      }

      // Brand-new user: the three onboarding screens.
      final box = Hive.box<dynamic>('account');
      await box.clear();
      failures.addAll(
        await pumpCase(
          tester,
          c,
          PrototypePage(now: () => DateTime(2026, 11, 9, 9)),
          'Onboarding 1',
        ),
      );
      for (final step in [2, 3]) {
        final next = find.byKey(const ValueKey('introNext'));
        await tester.fling(
          find.byType(Scrollable).first,
          const Offset(0, 3000),
          5000,
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          next,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(next);
        await tester.pumpAndSettle();
        check('Onboarding $step');
        await scrollThrough(tester, check, 'Onboarding $step');
      }
      // Skip → start → activity → character → setup step 1 with the plan
      // editor, then the habit dialog.
      for (var i = 0; i < 2; i++) {
        final back = find.byKey(const ValueKey('introBack'));
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();
      }
      await walkFirstRun(tester, start: false);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('setupBack')));
        await tester.pumpAndSettle();
      }
      check('Story setup with plan');
      final addHabit = find.byKey(const ValueKey('addHabit'));
      await tester.scrollUntilVisible(
        addHabit,
        200,
        scrollable: find
            .descendant(
              of: find.byType(StorySetupFlow),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(addHabit);
      await tester.pumpAndSettle();
      check('Add habit dialog');
      await scrollDialog('Add habit dialog');
      Navigator.of(tester.element(find.byType(AlertDialog).last)).pop();
      await tester.pumpAndSettle();
      final addActivity = find.byKey(const ValueKey('addActivity'));
      await tester.ensureVisible(addActivity);
      await tester.pumpAndSettle();
      await tester.tap(addActivity);
      await tester.pumpAndSettle();
      check('Add activity dialog');
      await scrollDialog('Add activity dialog');
      await tester.pumpWidget(const SizedBox());

      // Active Story with two activities and four habits: Today + dialog.
      final start = DateTime(2026, 11, 2);
      final s = StoryState()
        ..begin(
          start,
          name: 'Get stronger and finish my course',
          outcome: 'Course certificate',
          reason: '',
          nextMonday: false,
          activities: [
            ActivityTemplates.byId('gym')!.make(),
            ActivityTemplates.byId('study')!.make(),
            for (final id in ['bed', 'shower', 'clean', 'water'])
              ActivityTemplates.byId(id)!.make(),
          ],
        );
      await box.clear();
      await box.put(StoryRepository.key, s.toMap());
      failures.addAll(
        await pumpCase(
          tester,
          c,
          PrototypePage(now: () => DateTime(2026, 11, 4, 9)),
          'Today with habits',
        ),
      );
      await scrollThrough(tester, check, 'Today with habits');
      final record = find.text('Record today');
      await tester.scrollUntilVisible(
        record,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(record);
      await tester.pumpAndSettle();
      check('Today dialog');
      await scrollDialog('Today dialog');
      await tester.pumpWidget(const SizedBox());

      // Dream card with the pace math open, and the next-home tour.
      final hold = debugFixture('hold')!;
      hold.story
        ..dream = 'Open my own barbershop and hire two friends'
        ..dreamReward = 'Professional clippers';
      await box.clear();
      await box.put(StoryRepository.key, hold.story.toMap());
      failures.addAll(
        await pumpCase(
          tester,
          c,
          PrototypePage(now: () => hold.now),
          'Dream card',
        ),
      );
      final paceMath = find.byKey(const ValueKey('paceMath'));
      await tester.scrollUntilVisible(
        paceMath,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(paceMath);
      await tester.pumpAndSettle();
      check('Dream card with math');
      await scrollThrough(tester, check, 'Dream card with math');
      await tester.pumpWidget(const SizedBox());
      failures.addAll(
        await pumpCase(
          tester,
          c,
          TourPage(
            data: hold.story,
            now: hold.now,
            home: Homes.byId('studio')!,
          ),
          'Next-home tour',
        ),
      );
      await scrollThrough(tester, check, 'Next-home tour');
      await tester.pumpWidget(const SizedBox());
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('goal length and journey screens lay out (session 12)', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    final box = Hive.box<dynamic>('account');
    final fixtures = {
      for (final n in ['old_save', 'journey_1_27', 'journey_12_180'])
        n: debugFixture(n)!,
    };
    for (final c in _cases) {
      void check(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      Future<void> scrollDialog(String where) async {
        final list = find.descendant(
          of: find.byType(AlertDialog).last,
          matching: find.byType(Scrollable),
        );
        if (list.evaluate().isEmpty) return;
        for (var i = 0; i < 6; i++) {
          await tester.drag(
            list.first,
            const Offset(0, -300),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          check('$where (scrolled)');
        }
      }

      Future<void> tapKey(String key) async {
        final f = find.byKey(ValueKey(key));
        await tester.fling(
          find.byType(Scrollable).first,
          const Offset(0, 3000),
          5000,
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          f,
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 200,
        );
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> open(String name, String label) async {
        final f = fixtures[name]!;
        await box.clear();
        await box.put(StoryRepository.key, f.story.toMap());
        failures.addAll(
          await pumpCase(tester, c, PrototypePage(now: () => f.now), label),
        );
        await scrollThrough(tester, check, label);
      }

      // An old save: "How long is your goal?" once on Home.
      await open('old_save', 'Goal question');
      await tester.pumpWidget(const SizedBox());

      // The house reached on a 1-month goal: celebration + What's next?
      await open('journey_1_27', 'Journey end');
      await tapKey('newGoal');
      check('New goal dialog');
      await scrollDialog('New goal dialog');
      Navigator.of(tester.element(find.byType(AlertDialog).last)).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      // Mid-journey: Account goal panel, Edit, and the confirm.
      await open('journey_12_180', 'Journey middle');
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();
      check('Account goal panel');
      await tapKey('editGoal');
      check('Edit goal dialog');
      final less = find.byKey(const ValueKey('goalLess'));
      await tester.ensureVisible(less);
      await tester.pumpAndSettle();
      await tester.tap(less);
      await tester.pumpAndSettle();
      await scrollDialog('Edit goal dialog');
      final save = find.byKey(const ValueKey('goalDialogSave'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      check('Goal change confirm');
      expect(find.byKey(const ValueKey('goalConfirm')), findsOneWidget);
      await scrollDialog('Goal change confirm');
      await tester.pumpWidget(const SizedBox());
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('clock in / clock out screens lay out (session 12)', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    final box = Hive.box<dynamic>('account');
    for (final c in _cases) {
      void check(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      Future<void> tapKey(String key) async {
        final f = find.byKey(ValueKey(key));
        await tester.fling(
          find.byType(Scrollable).first,
          const Offset(0, 3000),
          5000,
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          f,
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 200,
        );
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> open(String name, String label) async {
        final f = debugFixture(name)!;
        await box.clear();
        await box.put(StoryRepository.key, f.story.toMap());
        failures.addAll(
          await pumpCase(tester, c, PrototypePage(now: () => f.now), label),
        );
      }

      // Clock in from the Today panel: the banner replaces the button.
      await open('clock_ready', 'Clock in');
      await scrollThrough(tester, check, 'Clock in');
      await tapKey('clockIn:gym');
      check('Clocked in');
      await tester.fling(
        find.byType(Scrollable).first,
        const Offset(0, 3000),
        5000,
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('clockBanner')),
        200,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 200,
      );
      expect(find.byKey(const ValueKey('clockIn:gym')), findsNothing);
      await scrollThrough(tester, check, 'Clocked in');
      await tester.pumpWidget(const SizedBox());

      // Clock out after 42 minutes: coming home, then the recap.
      await open('clock_away', 'At the gym');
      await tapKey('clockOut');
      check('Clock out recap');
      expect(find.byType(AlertDialog), findsOneWidget, reason: '$c recap');
      Navigator.of(tester.element(find.byType(AlertDialog).last)).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      // Forgot to clock out: asked on open; the real end time picker.
      await open('clock_forgot', 'Forgot to clock out');
      expect(find.byKey(const ValueKey('forgotClock')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('forgotEndTime')));
      await tester.pumpAndSettle();
      check('End time picker');
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      // Past midnight: the explanation line, then Clock out now.
      await open('clock_midnight', 'Forgot past midnight');
      expect(find.textContaining('up to midnight'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('forgotNow')));
      await tester.pumpAndSettle();
      check('Midnight recap');
      await tester.pumpWidget(const SizedBox());
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('raise card and pay statement lay out (session 13)', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    final box = Hive.box<dynamic>('account');
    final f = debugFixture('raise')!;
    expect(f.story.raises.length, greaterThan(f.story.raisesSeen));
    final raiseStub = PayStub.calculate(
      '2026-11-16',
      '2026-11-22',
      '2026-11-23',
      61920,
      36,
      1720,
    );
    for (final c in _cases) {
      void check(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      await box.clear();
      await box.put(StoryRepository.key, f.story.toMap());
      failures.addAll(
        await pumpCase(tester, c, PrototypePage(now: () => f.now), 'Raise'),
      );
      expect(find.byKey(const ValueKey('raiseCard')), findsOneWidget);
      await scrollThrough(tester, check, 'Raise card');
      await tester.pumpWidget(const SizedBox());
      failures.addAll(
        await pumpCase(
          tester,
          c,
          Scaffold(
            body: PayStatementSheet(
              stub: raiseStub,
              history: [raiseStub],
              raiseWage: 1805,
            ),
          ),
          'Raise statement',
        ),
      );
      expect(find.byKey(const Key('statement-raise')), findsOneWidget);
      await scrollThrough(tester, check, 'Raise statement');
      await tester.pumpWidget(const SizedBox());
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  testWidgets('where and how you get there lay out (session 13)', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    final box = Hive.box<dynamic>('account');
    for (final c in _cases) {
      void check(String where) {
        final error = tester.takeException();
        if (error != null) {
          failures.add('$where — $c: ${error.toString().split('\n').first}');
        }
      }

      // Account: Getting there (commute + where each activity happens).
      final f = debugFixture('clock_ready')!;
      await box.clear();
      await box.put(StoryRepository.key, f.story.toMap());
      failures.addAll(
        await pumpCase(tester, c, PrototypePage(now: () => f.now), 'Account'),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();
      final where = find.byKey(const ValueKey('where:gym'));
      await tester.scrollUntilVisible(
        where,
        200,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 200,
      );
      await tester.pumpAndSettle();
      check('Getting there panel');
      await tester.tap(where);
      await tester.pumpAndSettle();
      check('Where dialog');
      await scrollThrough(
        tester,
        check,
        'Where dialog',
        scrollable: find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      // The activity editor with the Where picker, and the setup dialog
      // with the commute picker.
      for (final (label, dialog) in [
        ('Activity editor', const ActivityEditDialog(kind: ActivityKind.timed)),
        (
          'Setup with commute',
          StorySetupFlow(
            goalMonths: 3,
            initial: {
              'title': 'Get stronger',
              'outcome': 'Train',
              'why': '',
              'activities': [ActivityTemplates.byId('gym')!.make()],
            },
          ),
        ),
      ]) {
        failures.addAll(
          await pumpCase(tester, c, Scaffold(body: dialog), label),
        );
        await scrollThrough(tester, check, label);
        await tester.pumpWidget(const SizedBox());
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
