// What the app keeps of a wallet outside the vault, taken away once the
// vault has removed it.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notifications.dart';
import 'state.dart';

/// Forgets [walletId] everywhere the app holds it, once the vault no
/// longer does.
///
/// Takes the [container] rather than a ref, since the screen that asks
/// may be left before the last step. A step that fails is no reason to
/// say the removal failed: the wallet is gone from the vault.
Future<void> forgetRemovedWallet(
  ProviderContainer container,
  String walletId,
) async {
  container.invalidate(walletsProvider);
  try {
    await container.read(notificationServiceProvider).cancelForWallet(walletId);
  } catch (_) {
    // Nothing to reach, as in a test, or a platform that refused.
  }
}
