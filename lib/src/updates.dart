// Release updates: what the core says about a newer version, and when
// the app tells it that a session is open.
//
// The core decides all of it and keeps it in the vault: when it asks
// the site (gerfaut-wallet.com/releases/android.json) on its own (at
// most once a day, never within a day of the first session, and a day
// Tor is needed and not running does not count), which release is
// worth announcing (a release candidate only to who asked for them) and
// which one the user closed. The request is the same either way.
// The request takes the route the syncs take: with a server reached
// through Tor it goes through Tor, and with Tor out of reach it does not
// go at all. The check of a session never starts the built-in Tor for
// itself, as the price widget does not: it
// waits for the one a sync or Live brought up, and the next return to
// the screen asks again. The app says when the wallets come on screen,
// never while it is locked or disguised, and shows what comes back.
// The About card can still ask on demand, and that one starts Tor.
//
// The addresses a version opens are constants of this file: nothing the
// network says can choose where the browser goes.

import 'dart:ffi' show Abi;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bridge.dart';
import 'disguise.dart';
import 'models.dart';
import 'state.dart';

/// Application version shown in About, and the one the core compares
/// releases with. The same as `version` in pubspec.yaml, which the
/// build stamps on the APK: a test fails the moment the two part, so a
/// release never announces itself to the people already running it.
const String appVersion = '0.2.0-rc.3';

/// Where "View release" goes, and "Get" on a processor no file is for:
/// the Android card of the download page of the site.
const String releasePageUrl = 'https://gerfaut-wallet.com/download#android';

/// Where they go for a release candidate: the site leads to the files of
/// the one being tested. An installed app keeps this address.
const String candidatePageUrl = 'https://gerfaut-wallet.com/candidate/android';

/// What is said beside a version that is a release candidate.
const String candidateLine = 'Release candidate, for testing.';

/// Where "Report a problem" goes: the site sends it on to the issues of
/// this repository. An installed app keeps this address.
const String issuesPageUrl = 'https://gerfaut-wallet.com/issues/android';

/// Whether a version of this app is a beta: every 0.x version is, and
/// the label goes away by itself at 1.0.0.
bool isBetaVersion(String version) => version.startsWith('0.');

/// A debug build can be told a version is out, to see the notice
/// without publishing anything:
/// `--dart-define=GERFAUT_DEBUG_LATEST=9.9.9`. Read only in debug mode,
/// in place of asking the core, and named as it is written.
const String _debugLatest = String.fromEnvironment('GERFAUT_DEBUG_LATEST');

/// A version offered, and whether it is a release candidate.
typedef Offer = ({String version, bool isCandidate});

/// The page [isCandidate] says a version is downloaded from.
Uri downloadPage({required bool isCandidate}) =>
    Uri.parse(isCandidate ? candidatePageUrl : releasePageUrl);

/// The processor this app was built for: an update of the same kind
/// always installs over it.
final abiProvider = Provider<Abi>((_) => Abi.current());

/// Where "Get" has the browser download a version: the file for [abi],
/// or the page on a processor no file is for. The site leads each
/// address to the file of the version it offers, so an installed app
/// keeps them. The one place to change when the app is listed on a store.
Uri downloadAddress({required bool isCandidate, required Abi abi}) =>
    switch ((abi, isCandidate)) {
      (Abi.androidArm64, false) => Uri.parse(
        'https://gerfaut-wallet.com/get/android/arm64-v8a',
      ),
      (Abi.androidArm64, true) => Uri.parse(
        'https://gerfaut-wallet.com/get/candidate/android/arm64-v8a',
      ),
      (Abi.androidArm, false) => Uri.parse(
        'https://gerfaut-wallet.com/get/android/armeabi-v7a',
      ),
      (Abi.androidArm, true) => Uri.parse(
        'https://gerfaut-wallet.com/get/candidate/android/armeabi-v7a',
      ),
      (Abi.androidX64, false) => Uri.parse(
        'https://gerfaut-wallet.com/get/android/x86_64',
      ),
      (Abi.androidX64, true) => Uri.parse(
        'https://gerfaut-wallet.com/get/candidate/android/x86_64',
      ),
      _ => downloadPage(isCandidate: isCandidate),
    };

class UpdateState {
  const UpdateState({this.status = const UpdateStatus(), this.notice});

  /// What the core said last.
  final UpdateStatus status;

  /// The release the home card names; null when there is nothing to
  /// say. Taken from the core as the wallets came on screen: the card
  /// speaks of a release known before the session, never of one found
  /// during it, so nothing moves under a finger.
  final Offer? notice;

  /// The automatic check is on.
  bool get automatic => status.automatic;
}

class UpdateController extends Notifier<UpdateState> {
  @override
  UpdateState build() => const UpdateState();

  GerfautBridge get _bridge => ref.read(bridgeProvider);

  /// Reads what the core says, asking the site nothing. A core that does
  /// not answer leaves everything as it was.
  Future<void> load() async {
    try {
      final status = await _bridge.updateStatus(appVersion);
      state = UpdateState(status: status, notice: state.notice);
    } catch (_) {
      // Nothing read, nothing changed.
    }
  }

  /// The wallets just came on screen: at launch, after an unlock, or
  /// back from the background. A release already known is announced
  /// now; one the core finds now is announced the next time.
  ///
  /// Nothing while disguised: the notice names Gerfaut.
  Future<void> sessionStarted() async {
    final disguise = ref.read(disguiseProvider);
    if (!disguise.loaded || disguise.disguised) {
      state = UpdateState(status: state.status);
      return;
    }
    if (kDebugMode && _debugLatest.isNotEmpty) {
      state = UpdateState(
        status: state.status,
        notice: (version: _debugLatest, isCandidate: false),
      );
      return;
    }
    try {
      final known = await _bridge.updateStatus(appVersion);
      state = UpdateState(status: known, notice: _announced(known));
      _follow(await _bridge.updateSession(appVersion));
    } catch (_) {
      // A core that did not answer: nothing more to say.
    }
  }

  /// Takes what the core says now. A notice already up follows the
  /// facts; none comes up mid-session.
  void _follow(UpdateStatus status) {
    state = UpdateState(
      status: status,
      notice: state.notice == null ? null : _announced(status),
    );
  }

  Offer? _announced(UpdateStatus status) => switch (status.announce) {
    null => null,
    final version => (version: version, isCandidate: status.isCandidate),
  };

  /// The button in About: asks now, due or not, and gives back what the
  /// core says. A check that fails throws its [BridgeException], once
  /// what the core noted of it is read.
  Future<UpdateStatus> checkNow() async {
    try {
      final status = await _bridge.checkUpdate(appVersion);
      _follow(status);
      return status;
    } on BridgeException {
      await load();
      rethrow;
    }
  }

  void setAutomatic(bool on) {
    state = UpdateState(
      status: state.status.withSettings(automatic: on),
      notice: state.notice,
    );
    _bridge.setUpdateAutomatic(on).catchError((_) {}).whenComplete(load);
  }

  /// Offers release candidates too, or releases only. The site is asked
  /// nothing: the core answers from its last check, and a notice on a
  /// candidate nobody wants any more goes with the setting.
  Future<void> setCandidates(bool on) async {
    state = UpdateState(
      status: state.status.withSettings(candidates: on),
      notice: state.notice,
    );
    try {
      await _bridge.setUpdateCandidates(on);
    } catch (_) {
      // Not kept: what the core says next puts the switch back.
    }
    try {
      _follow(await _bridge.updateStatus(appVersion));
    } catch (_) {
      // Nothing read, nothing changed.
    }
  }

  /// Closes the notice for the release it names, for good.
  void dismiss() {
    final notice = state.notice;
    if (notice == null) return;
    state = UpdateState(status: state.status);
    _bridge.dismissUpdate(notice.version).catchError((_) {}).whenComplete(load);
  }
}

/// What the core says about newer releases.
final updateProvider = NotifierProvider<UpdateController, UpdateState>(
  UpdateController.new,
);
