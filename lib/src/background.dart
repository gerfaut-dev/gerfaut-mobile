// The background check: a sync the system runs while Gerfaut is closed,
// so a transaction that lands overnight is told in the morning, and a
// timelock in time. Android runs it at the cadence it is given.
//
// It talks to the backend already configured for the workspace network
// and, when the notification of a new version is on, to the site for the
// latest version, once a day at most. There is no Gerfaut server in this
// path, and the isolate posts what it finds locally.

import 'package:workmanager/workmanager.dart';

import 'bridge.dart';
import 'disguise.dart';
import 'home_widgets.dart';
import 'models.dart';
import 'notifications.dart';
import 'quiet_errors.dart';
import 'updates.dart' show appVersion;
import 'vault_key.dart';
import 'prefs.dart';

/// The one task Gerfaut registers. A stable name: registering again
/// with the same one replaces the schedule instead of adding a second.
const String backgroundTaskName = 'gerfaut.check';

/// Registers the periodic check at `seconds`, or cancels it at zero.
///
/// Android never runs a periodic task more often than every fifteen
/// minutes and delays it further to save battery. The settings say so
/// rather than promise what the system does not honour.
Future<void> registerBackgroundCheck(int seconds) async {
  final manager = Workmanager();
  if (seconds <= 0) {
    await manager.cancelByUniqueName(backgroundTaskName);
    return;
  }
  await manager.registerPeriodicTask(
    backgroundTaskName,
    backgroundTaskName,
    frequency: Duration(seconds: seconds),
    constraints: Constraints(
      networkType: NetworkType.connected,
      requiresBatteryNotLow: true,
    ),
    // The cadence the user just chose is the one that must run.
    existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
  );
}

/// The companion task that repaints the home-screen widgets while the
/// app is closed. Registered only while at least one widget is placed.
const String widgetsTaskName = 'gerfaut.widgets';

/// Registers the periodic widget refresh, or cancels it when nothing is
/// left to refresh. Fifteen minutes is the floor Android grants a
/// periodic task, and it delays further to save battery.
Future<void> registerWidgetRefresh(bool wanted) async {
  final manager = Workmanager();
  if (!wanted) {
    await manager.cancelByUniqueName(widgetsTaskName);
    return;
  }
  await manager.registerPeriodicTask(
    widgetsTaskName,
    widgetsTaskName,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(
      networkType: NetworkType.connected,
      requiresBatteryNotLow: true,
    ),
    // Update, not replace: registering again at every app start must
    // not push the next run another period away.
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}

/// The task that looks for a newer version while the app is closed.
/// Registered only while the notification of a new version is on.
const String updateTaskName = 'gerfaut.update';

/// Registers the check for a newer version, or cancels it.
///
/// Twice a day, for a request once a day: the core holds the check to
/// that, and a task that came a minute before the day was over would
/// otherwise wait for the next one. The first turn waits too, since the
/// session that registers it has just looked.
Future<void> registerUpdateCheck(bool wanted) async {
  final manager = Workmanager();
  if (!wanted) {
    await manager.cancelByUniqueName(updateTaskName);
    return;
  }
  await manager.registerPeriodicTask(
    updateTaskName,
    updateTaskName,
    frequency: const Duration(hours: 12),
    initialDelay: const Duration(hours: 12),
    constraints: Constraints(
      networkType: NetworkType.connected,
      requiresBatteryNotLow: true,
    ),
    // Registered again at every start, like the widgets' own.
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}

/// The entry point the system calls in a fresh isolate. Top level and
/// annotated, or the tree shaker drops it from a release build.
@pragma('vm:entry-point')
void callbackDispatcher() {
  quietErrorsInRelease();
  Workmanager().executeTask(
    (task, _) => switch (task) {
      widgetsTaskName => refreshWidgets(),
      updateTaskName => runUpdateCheck(),
      _ => runBackgroundCheck(),
    },
  );
}

/// Asks the core for a newer version, if a day has gone by, and says the
/// one it has to say. Nothing is sent while the check or its
/// notification is off, nor while the app is disguised.
Future<bool> runUpdateCheck({
  GerfautBridge bridge = const RustBridge(),
  NotificationService? service,
  Future<void> Function() bootstrap = bootstrapGerfaut,
  Future<bool> Function() isDisguised = isDisguisedFromDisk,
}) async {
  try {
    await bootstrap();
    await _lookForUpdate(
      bridge,
      service ?? LocalNotificationService(),
      isDisguised,
    );
  } catch (_) {
    // The vault is held by another opener, or the platform refused: the
    // next turn is soon enough.
  }
  return true;
}

Future<void> _lookForUpdate(
  GerfautBridge bridge,
  NotificationService service,
  Future<bool> Function() isDisguised,
) async {
  final known = await bridge.updateStatus(appVersion);
  if (!known.automatic || !known.notify || await isDisguised()) return;
  // Silenced in the system settings, it would ask the site for nothing.
  if (!await service.updateDeliverable()) return;
  await announceUpdate(
    bridge,
    service,
    await bridge.updateSession(appVersion),
    isDisguised: isDisguised,
  );
}

/// Opens the vault, syncs every wallet of the workspace network, and
/// posts what the sync found. Returns false only when the check could
/// not run at all, which asks the system to try again later.
Future<bool> runBackgroundCheck({
  GerfautBridge bridge = const RustBridge(),
  NotificationService? service,
  Future<void> Function() bootstrap = bootstrapGerfaut,
  Future<bool> Function() isDisguised = isDisguisedFromDisk,
  DateTime? now,
}) async {
  try {
    await bootstrap();
    final settings = await bridge.getSettings();
    final prefs = settings.appPrefs;
    // The isolate reads the same preferences the screens write: a check
    // that the user turned off must not notify, and must not sync. It
    // serves both notices: either one is enough for it to look.
    if (!settings.preferences.notifies) return true;
    // Nothing is posted while disguised. The isolate has no channel to
    // the activity, so it reads the marker the activity keeps on disk.
    if (await isDisguised()) return true;
    final cadence = AppPrefs(prefs).background;
    // Under Live this task is the safety net, for when Android stopped
    // the service, or it has no server to follow the wallets on. While
    // it follows them it has everything covered, and a full sync every
    // quarter hour would only cost data and battery. The watch lives in
    // this same process, so the core can say.
    if (cadence == BackgroundCheck.live &&
        (await bridge.liveStatus()).state.follows) {
      return true;
    }
    final notices = service ?? LocalNotificationService();
    try {
      final SyncAllReport report;
      try {
        report = await bridge.syncAll(settings.activeNetwork);
      } finally {
        // The settings say when the last check looked, and so whether
        // Android lets it run at all: a check that failed still ran.
        await _stamp(bridge, now ?? DateTime.now());
      }
      // Only what nobody has said yet. A wallet's first sync is an
      // import, and the core keeps none of it as news. Claimed with the
      // notice of transactions off too, and dropped: turned on later, it
      // must not tell of what came before.
      final claimed = await claimAll(bridge, report.reports);
      await announceFromVault(
        bridge,
        notices,
        claimed,
        isDisguised: isDisguised,
      );
    } finally {
      // After a sync that failed too: a timelock runs down whether or
      // not the server answers, and the core says nothing of a wallet
      // synced too long ago.
      await announceTimelocksFromVault(
        bridge,
        notices,
        isDisguised: isDisguised,
      );
    }
    // A Tor the sync brought up is running now, and the check goes
    // through it: on its own, that one never starts Tor.
    await _lookForUpdate(bridge, notices, isDisguised);
    return true;
  } on VaultInUseException {
    // Another opener holds the vault. It is healthy, and whoever holds
    // it watches the same wallets: this turn is skipped, quietly.
    return true;
  } catch (_) {
    // A backend that did not answer is not a reason to retry in a
    // tight loop: the next scheduled check is soon enough.
    return true;
  }
}

/// Keeps when this turn looked. A vault that will not take it costs the
/// settings a line, never the turn its notices.
Future<void> _stamp(GerfautBridge bridge, DateTime at) async {
  try {
    await bridge.setAppPref(Pref.lastCheck, AppPref.lastCheck.encode(at));
  } catch (_) {}
}

/// Starts the scheduler. Called once from `main`, never from a test.
Future<void> initBackgroundChecks() =>
    Workmanager().initialize(callbackDispatcher);
