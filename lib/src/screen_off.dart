// The phone's screen going off, as the platform tells it.
//
// Whoever turns the screen back on may not be the one who turned it
// off, so the app lock does not wait out its delay for that: it comes
// up at once. Android says so when the screen goes off; iOS when the
// phone locks and its data protection closes, which needs a passcode
// on the phone, without which nothing is locked anyway.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tells when the screen goes off. Behind an interface so no test ever
/// reaches the platform.
abstract class ScreenOffWatch {
  /// Calls [onScreenOff] each time the screen goes off, until [stop].
  void start(void Function() onScreenOff);

  void stop();
}

/// The real watch: a method channel the platform calls into.
class SystemScreenOffWatch implements ScreenOffWatch {
  const SystemScreenOffWatch();

  static const MethodChannel _channel = MethodChannel('gerfaut/screen');

  @override
  void start(void Function() onScreenOff) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'screenOff') throw MissingPluginException();
      onScreenOff();
    });
  }

  @override
  void stop() => _channel.setMethodCallHandler(null);
}

/// The watch in use. Widget tests override this with a fake.
final screenOffWatchProvider = Provider<ScreenOffWatch>(
  (ref) => const SystemScreenOffWatch(),
);
