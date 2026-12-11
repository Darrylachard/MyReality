// Backup restore: validation, the one-write restore with a beforeRestore
// copy, failure handling and restore from the load-error screen.
//
// Uses temporary-directory or in-memory Hive boxes and fixed dates only.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

final _monday = DateTime(2026, 11, 2);
final _now = DateTime(2026, 11, 5); // Thursday of the first week.

StoryState _story(String name, {int days = 3, int saved = 0}) {
  final s = StoryState()
    ..begin(
      _monday,
      name: name,
      outcome: 'Demo',
      reason: 'Learn',
      minutes: 120,
      nextMonday: false,
    );
  for (var i = 0; i < days; i++) {
    s.record(addDays(_monday, i), 120, 'Note $i', '');
  }
  if (saved > 0) {
    s.ledger.add(MoneyEntry('t', '2026-11-02', 'Test', 'savings', 'x', saved));
  }
  return s;
}

/// Exactly what "Copy backup" puts on the clipboard.
String _export(StoryState s) =>
    const JsonEncoder.withIndent('  ').convert(s.toMap());

String _messageFor(String text) {
  try {
    parseBackup(text, _now);
  } on BackupException catch (e) {
    return e.message;
  }
  fail('Expected the backup to be rejected');
}

/// Forwards to a real box but fails on flush, after the values were written.
class _FlushFailsBox implements Box<dynamic> {
  _FlushFailsBox(this.inner);
  final Box<dynamic> inner;
  bool failFlush = true;
  @override
  bool containsKey(dynamic key) => inner.containsKey(key);
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      inner.get(key, defaultValue: defaultValue);
  @override
  Future<void> put(dynamic key, dynamic value) => inner.put(key, value);
  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) => inner.putAll(entries);
  @override
  Future<void> delete(dynamic key) => inner.delete(key);
  @override
  Future<void> flush() async {
    if (failFlush) {
      failFlush = false; // The rollback's own flush succeeds.
      throw const FileSystemException('disk full');
    }
    await inner.flush();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('parseBackup', () {
    test('accepts exactly what Copy backup exports', () {
      final original = _story('Round trip', saved: 2500);
      final parsed = parseBackup(_export(original), _now);
      expect(parsed.toMap(), original.toMap());
    });

    test('rejects text that is not JSON without showing raw errors', () {
      final message = _messageFor('hello, this is not a backup');
      expect(message, contains('incomplete or damaged'));
      expect(message, isNot(contains('Exception')));
      expect(_messageFor('   '), 'Paste your backup text first.');
    });

    test('rejects truncated backup text', () {
      final text = _export(_story('Cut off'));
      expect(
        _messageFor(text.substring(0, text.length ~/ 2)),
        contains('incomplete or damaged'),
      );
      expect(
        _messageFor(text.substring(0, text.length - 1)),
        contains('incomplete or damaged'),
      );
    });

    test('rejects other JSON shapes and unsupported schema versions', () {
      expect(_messageFor('[1, 2, 3]'), 'This isn’t a MyReality backup.');
      expect(_messageFor('{"name": "x"}'), 'This isn’t a MyReality backup.');
      final future = _story('Newer')..title = 'Newer';
      final map = future.toMap()..['version'] = 2;
      expect(_messageFor(jsonEncode(map)), contains('different app version'));
      map['version'] = '1';
      expect(_messageFor(jsonEncode(map)), contains('different app version'));
    });

    test('rejects missing fields and wrong types', () {
      final missing = _story('Missing').toMap()..remove('ledger');
      expect(_messageFor(jsonEncode(missing)), contains('incomplete'));
      final wrongType = _story('Wrong').toMap()..['title'] = 42;
      expect(_messageFor(jsonEncode(wrongType)), contains('damaged'));
      final badDate = _story('Date').toMap()..['start'] = 'not a date';
      expect(_messageFor(jsonEncode(badDate)), contains('damaged'));
      final badEntry = _story('Entry').toMap()
        ..['work'] = [
          {'day': '2026-11-02'},
        ];
      expect(_messageFor(jsonEncode(badEntry)), contains('damaged'));
    });
  });

  group('restore writes', () {
    late Directory directory;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('myreality_restore_');
      Hive.init(directory.path);
    });
    tearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });

    test(
      'keeps only the latest beforeRestore copy and survives reopen',
      () async {
        var box = await Hive.openBox<dynamic>('account');
        final repo = StoryRepository(box);
        await repo.update(_now, (s) {
          s.begin(
            _monday,
            name: 'Current',
            outcome: 'Demo',
            reason: '',
            minutes: 120,
            nextMonday: false,
          );
          s.record(_now, 60, 'Current work', '');
        });
        final current = repo.state.toMap();

        final backupA = parseBackup(_export(_story('Backup A')), _now);
        await repo.restore(_now, backupA);
        expect(repo.state.title, 'Backup A');
        expect(box.get(StoryRepository.key), repo.state.toMap());
        expect(box.get(StoryRepository.beforeRestoreKey), current);

        final afterA = repo.state.toMap();
        final backupB = parseBackup(_export(_story('Backup B')), _now);
        await repo.restore(_now, backupB);
        expect(box.get(StoryRepository.beforeRestoreKey), afterA);

        final active = repo.state.toMap();
        await Hive.close();
        Hive.init(directory.path);
        box = await Hive.openBox<dynamic>('account');
        expect(StoryRepository(box).state.toMap(), active);
        expect(box.get(StoryRepository.beforeRestoreKey), afterA);
      },
    );

    test('a failed write keeps the original save active', () async {
      var box = await Hive.openBox<dynamic>('account');
      final repo = StoryRepository(box);
      await repo.update(_now, (s) => s.why = 'Original');
      final original = repo.state.toMap();
      await box.close();
      await expectLater(
        repo.restore(_now, _story('Never written')),
        throwsA(anything),
      );
      expect(repo.state.toMap(), original);
      box = await Hive.openBox<dynamic>('account');
      expect(box.get(StoryRepository.key), original);
      expect(box.containsKey(StoryRepository.beforeRestoreKey), isFalse);
    });

    test('a failed flush rolls both keys back', () async {
      final inner = await Hive.openBox<dynamic>('account');
      final repo = StoryRepository(inner);
      await repo.update(_now, (s) => s.why = 'Original');
      final original = repo.state.toMap();
      final olderCopy = {'version': 1, 'note': 'older copy'};
      await inner.put(StoryRepository.beforeRestoreKey, olderCopy);
      final failing = _FlushFailsBox(inner);
      await expectLater(
        StoryRepository.writeRestore(failing, _now, _story('Not flushed')),
        throwsA(isA<FileSystemException>()),
      );
      expect(inner.get(StoryRepository.key), original);
      expect(inner.get(StoryRepository.beforeRestoreKey), olderCopy);
    });

    test('restores over an unreadable save and keeps it raw', () async {
      final box = await Hive.openBox<dynamic>('account');
      final unreadable = {'version': 999, 'privateNote': 'Keep me'};
      await box.put(StoryRepository.key, unreadable);
      expect(() => StoryRepository(box), throwsStateError);
      final restored = await StoryRepository.writeRestore(
        box,
        _now,
        parseBackup(_export(_story('Rescued')), _now),
      );
      expect(box.get(StoryRepository.beforeRestoreKey), unreadable);
      expect(StoryRepository(box).state.toMap(), restored.toMap());
      expect(restored.title, 'Rescued');
    });
  });

  group('restore screens', () {
    setUp(() async {
      await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
    });
    tearDown(() async {
      await Hive.close();
    });

    Future<void> pumpPage(WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(now: () => _now),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openAccountRestore(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.text('Restore from backup');
      await tester.scrollUntilVisible(
        button,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('invalid text shows a short error and writes nothing', (
      tester,
    ) async {
      final box = Hive.box<dynamic>('account');
      final current = _story('Current').toMap();
      await box.put(StoryRepository.key, current);
      await pumpPage(tester);
      final saved = box.get(StoryRepository.key);
      await openAccountRestore(tester);
      await tester.enterText(find.byType(TextField), '{"truncated": ');
      await tester.tap(find.text('Check backup'));
      await tester.pumpAndSettle();
      expect(find.textContaining('incomplete or damaged'), findsOneWidget);
      expect(find.textContaining('FormatException'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(box.get(StoryRepository.key), saved);
      expect(box.containsKey(StoryRepository.beforeRestoreKey), isFalse);
    });

    testWidgets('preview, cancel, then confirm replaces the Story', (
      tester,
    ) async {
      final box = Hive.box<dynamic>('account');
      await box.put(StoryRepository.key, _story('Current').toMap());
      await pumpPage(tester);
      final saved = box.get(StoryRepository.key);

      Future<void> pasteAndCheck() async {
        await openAccountRestore(tester);
        await tester.enterText(
          find.byType(TextField),
          _export(_story('From backup', days: 2, saved: 4250)),
        );
        await tester.tap(find.text('Check backup'));
        await tester.pumpAndSettle();
      }

      await pasteAndCheck();
      expect(find.text('Replace current Story?'), findsOneWidget);
      expect(find.text('From backup'), findsOneWidget);
      expect(find.text('Nov 2, 2026 – Nov 22, 2026'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text(r'$42.50'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(box.get(StoryRepository.key), saved);

      await pasteAndCheck();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      expect(find.text('Backup restored.'), findsOneWidget);
      expect(
        StoryState.fromMap(box.get(StoryRepository.key) as Map).title,
        'From backup',
      );
      expect(box.get(StoryRepository.beforeRestoreKey), saved);
    });

    testWidgets('restore is offered on the load-error screen', (tester) async {
      final box = Hive.box<dynamic>('account');
      final unreadable = {'version': 999, 'privateNote': 'Keep me'};
      await box.put(StoryRepository.key, unreadable);
      await pumpPage(tester);
      expect(find.textContaining('could not be loaded'), findsOneWidget);
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _export(_story('Rescue')));
      await tester.tap(find.text('Check backup'));
      await tester.pumpAndSettle();
      expect(
        find.text('The unreadable save is kept as a copy on this device.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      expect(find.text('Backup restored.'), findsOneWidget);
      expect(find.textContaining('could not be loaded'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Rescue'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Rescue'), findsWidgets);
      expect(box.get(StoryRepository.beforeRestoreKey), unreadable);
    });
  });
}
