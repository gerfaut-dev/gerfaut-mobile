import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/src/documents.dart';
import 'package:gerfaut/src/lock.dart';

import 'lock_test.dart' show lockedApp;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('gerfaut/files');

  /// The activity answering every save with one refusal.
  void refuseWith(String code, String message) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: code, message: message);
        });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<DocumentSaveException> refusal() async {
    try {
      await const SystemDocumentSaver().save(
        bytes: Uint8List.fromList([1, 2, 3]),
        filename: 'a.gerfaut',
        mimeType: 'application/octet-stream',
      );
    } on DocumentSaveException catch (error) {
      return error;
    }
    fail('the save was not refused');
  }

  group('the save channel', () {
    test('a write that failed happened behind a dialog', () async {
      refuseWith('write_failed', 'the document could not be opened');
      final error = await refusal();
      expect(error.message, 'the document could not be opened');
      expect(error.dialogOpened, isTrue);
    });

    test('a save refused as busy leaves the first dialog its return', () async {
      // The dialog up is an earlier call's, and the lock was told about
      // that trip: taking the announcement back here would lock the app
      // when that dialog closes.
      refuseWith('busy', 'a save is already under way');
      final error = await refusal();
      expect(error.dialogOpened, isTrue);
    });

    test('a phone with nothing to save a file opened no dialog', () async {
      refuseWith('unavailable', 'no app on this device can save a file');
      final error = await refusal();
      expect(error.message, 'no app on this device can save a file');
      expect(error.dialogOpened, isFalse);
    });

    test('a refusal this build does not know opened no dialog', () async {
      refuseWith('something_new', 'refused');
      expect((await refusal()).dialogOpened, isFalse);
    });
  });

  group('a save dialog up while the lock moves', () {
    /// Every call the activity was sent, in order.
    late List<MethodCall> calls;

    /// Saves a file as the export screens do, the activity naming a place
    /// once [meanwhile] has happened behind its dialog.
    Future<bool> save(
      ProviderContainer app,
      LockController lock,
      void Function() meanwhile, {
      bool named = true,
    }) {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method != 'createDocument') return null;
            lock.noteHidden();
            meanwhile();
            return named;
          });
      return lock.excursion(
        () => app
            .read(documentSaverProvider)
            .save(
              bytes: Uint8List.fromList([1, 2, 3]),
              filename: 'a.csv',
              mimeType: 'text/csv',
            ),
      );
    }

    List<String> asked() => [for (final call in calls) call.method];

    /// The app unlocked, on a clock the test moves.
    Future<({ProviderContainer container, LockController lock, _Clock clock})>
    open() async {
      final app = lockedApp();
      final clock = _Clock();
      app.lock
        ..clock = (() => clock.now)
        ..uptime = (() => clock.now.difference(_Clock.start));
      await app.lock.unlock('1234');
      return (container: app.container, lock: app.lock, clock: clock);
    }

    test('writes nothing once the screen went off', () async {
      final app = await open();
      expect(await save(app.container, app.lock, app.lock.screenOff), isFalse);
      expect(asked(), ['createDocument', 'abandonDocument']);
    });

    test('writes nothing when the return is due to lock', () async {
      final app = await open();
      final saved = await save(app.container, app.lock, () {
        app.clock.now = app.clock.now.add(const Duration(hours: 1));
      });
      expect(saved, isFalse);
      expect(asked(), ['createDocument', 'abandonDocument']);
      app.lock.noteResumed();
      expect(app.container.read(lockProvider).locked, isTrue);
    });

    test('nor when the return locked before the answer came', () async {
      final app = await open();
      final saved = await save(app.container, app.lock, () {
        app.clock.now = app.clock.now.add(const Duration(hours: 1));
        app.lock.noteReturning();
      });
      expect(saved, isFalse);
      expect(asked(), ['createDocument', 'abandonDocument']);
    });

    test('nor when the lock came down and was opened again', () async {
      final app = await open();
      late Future<void> opened;
      final saved = await save(app.container, app.lock, () {
        app.lock.screenOff();
        opened = app.lock.unlock('1234');
      });
      await opened;
      expect(saved, isFalse);
      expect(asked(), ['createDocument', 'abandonDocument']);
    });

    test('an ordinary trip writes the bytes it was asked to', () async {
      final app = await open();
      final saved = await save(app.container, app.lock, () {
        app.clock.now = app.clock.now.add(const Duration(minutes: 5));
      });
      expect(saved, isTrue);
      expect(asked(), ['createDocument', 'writeDocument']);
      expect(calls.last.arguments, {
        'bytes': Uint8List.fromList([1, 2, 3]),
      });
      app.lock.noteResumed();
      expect(app.container.read(lockProvider).locked, isFalse);
    });

    test('with no lock set, the screen going off changes nothing', () async {
      final app = await open();
      app.lock.syncFromSettings(null);
      expect(await save(app.container, app.lock, app.lock.screenOff), isTrue);
      expect(asked(), ['createDocument', 'writeDocument']);
    });

    test('a dialog waved away leaves nothing to write or abandon', () async {
      final app = await open();
      expect(await save(app.container, app.lock, () {}, named: false), isFalse);
      expect(asked(), ['createDocument']);
    });
  });

  group('the open channel', () {
    void answer(Object? Function(MethodCall call) reply) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => reply(call));
    }

    test('asks for no more than the limit, of the types given', () async {
      MethodCall? asked;
      answer((call) {
        asked = call;
        return {
          'name': 'wallet.json',
          'size': 3,
          'bytes': Uint8List.fromList([1, 2, 3]),
        };
      });
      final file = await openBoundedFile(
        maxBytes: 64,
        mimeTypes: const ['text/plain'],
      );
      expect(asked!.method, 'openDocument');
      expect(asked!.arguments, {
        'mimeTypes': ['text/plain'],
        'maxBytes': 64,
      });
      expect(file!.name, 'wallet.json');
      expect(await file.length(), 3);
      expect(await file.readAsBytes(), [1, 2, 3]);
    });

    test('a file past the limit comes as its size alone', () async {
      answer((_) => {'name': 'holiday.mp4', 'size': 314572800, 'bytes': null});
      final file = await openBoundedFile(maxBytes: 64);
      expect(await file!.length(), 314572800);
      expect(await file.readAsBytes(), isEmpty);
    });

    test('a dismissed dialog picks nothing', () async {
      answer((_) => null);
      expect(await openBoundedFile(maxBytes: 64), isNull);
    });

    test('a file that could not be read says so', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'read_failed', message: 'EIO');
          });
      expect(openBoundedFile(maxBytes: 64), throwsA(isA<FileReadException>()));
    });

    test('no dialog to open is left to the caller', () async {
      refuseWith('unavailable', 'no app on this device can open a file');
      expect(openBoundedFile(maxBytes: 64), throwsA(isA<PlatformException>()));
    });
  });
}

/// A clock the test moves, both of the lock's at once.
class _Clock {
  static final DateTime start = DateTime(2026, 9, 25, 14);
  DateTime now = start;
}
