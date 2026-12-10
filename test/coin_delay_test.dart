// Where one coin stands on the path the balance card's digest speaks
// of, in the digest's own words: the phrase under each coin's row.

import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/src/models.dart';
import 'package:gerfaut/src/policy_text.dart';

import 'core_policies.dart';
import 'policy_fixtures.dart';

PolicySnapshot _core(String json) => PolicySnapshot.fromJson(corePolicy(json));

/// The three coins of the core's reference wallets: one past every
/// lock, one partway through, one unconfirmed.
final String _due = '${'a' * 64}:0';
final String _partway = '${'b' * 64}:0';
final String _unconfirmed = '${'c' * 64}:0';

void main() {
  test('a coin past the lock is open on a recovery path', () {
    final delay = coinDelay(_core(recoveryPathsPolicy), _due)!;

    expect(delay.text, 'Recovery open');
    expect(delay.tone, BranchTone.confirmed);
    expect(delay.open, isTrue);
    expect(delay.branchLabel, 'Recovery');
  });

  test('an unconfirmed coin has the whole lock ahead of it', () {
    final delay = coinDelay(_core(recoveryPathsPolicy), _unconfirmed)!;

    expect(delay.text, 'Recovery after about 30 days');
    expect(delay.tone, BranchTone.neutral);
    expect(delay.open, isFalse);
  });

  test('a coin partway through says how long it has left', () {
    final delay = coinDelay(_core(recoveryPathsPolicy), _partway)!;

    expect(delay.text, 'Recovery in about 2 days 5 hours');
    expect(delay.tone, BranchTone.pending);
    expect(delay.open, isFalse);
  });

  test('a locked coin with no count yet says it is locked', () {
    final json = lianaPolicyJson();
    final recovery = (json['branches'] as List)[1] as Map<String, dynamic>;
    recovery['coins'] = [
      {
        'outpoint': _partway,
        'state': {
          'kind': 'locked',
          'until': {
            'remaining_blocks': null,
            'remaining_seconds': null,
            'unlocks_at_unix': null,
          },
        },
        'tone': 'neutral',
      },
    ];

    final delay = coinDelay(PolicySnapshot.fromJson(json), _partway)!;

    expect(delay.text, 'Recovery locked');
    expect(delay.tone, BranchTone.neutral);
  });

  test('on a wallet whose only path waits, the primary path speaks', () {
    // Key B alone, once a coin has waited a year: no recovery path, so
    // the digest, and the coin, speak of the primary one.
    final json = lianaPolicyJson();
    final only = (json['branches'] as List)[1] as Map<String, dynamic>;
    only['role'] = 'primary';
    only['label'] = 'Primary';
    only['coins'] = [
      {
        'outpoint': _unconfirmed,
        'state': {'kind': 'waiting'},
        'tone': 'neutral',
      },
      {
        'outpoint': _due,
        'state': {'kind': 'unlocked'},
        'tone': 'confirmed',
      },
    ];
    json['branches'] = [only];
    final snapshot = PolicySnapshot.fromJson(json);

    expect(
      coinDelay(snapshot, _unconfirmed)!.text,
      'Spendable after about 1 year',
    );
    expect(coinDelay(snapshot, _due)!.text, 'Spendable now');
    expect(coinDelay(snapshot, _due)!.branchLabel, 'Primary');
  });

  test('with several paths, the phrase follows the digest, not the first '
      'locked path', () {
    // Emergency is put first: the digest still speaks of Recovery, and
    // so does the coin.
    final json = corePolicy(recoveryPathsPolicy);
    final branches = json['branches'] as List;
    final emergency = branches.removeAt(2);
    branches.insert(1, emergency);
    final snapshot = PolicySnapshot.fromJson(json);

    final delay = coinDelay(snapshot, _partway)!;

    expect(delay.branchLabel, 'Recovery');
    expect(delay.text, 'Recovery in about 2 days 5 hours');
    expect(digestBranch(snapshot)!.label, 'Recovery');
  });

  test('an absolute lock reads the same way on every coin', () {
    final delay = coinDelay(_core(absolutePolicy), _due)!;

    expect(delay.text, 'Recovery in about 10 days');
    expect(delay.tone, BranchTone.pending);
  });

  test('a wallet with no timelock has no phrase', () {
    expect(coinDelay(_core(multisigPolicy), _due), isNull);
    expect(
      coinDelay(PolicySnapshot.fromJson(singleKeyPolicyJson()), _due),
      isNull,
    );
    expect(
      coinDelay(PolicySnapshot.fromJson(addressPolicyJson()), _due),
      isNull,
    );
    expect(digestBranch(_core(multisigPolicy)), isNull);
  });

  test('a coin the path does not read has no phrase', () {
    expect(coinDelay(_core(recoveryPathsPolicy), '${'d' * 64}:0'), isNull);
    // A snapshot from before coins were read one by one.
    expect(coinDelay(PolicySnapshot.fromJson(lianaPolicyJson()), _due), isNull);
  });

  test('the digest says what the nearest locked coin says', () {
    final snapshot = _core(recoveryPathsPolicy);

    expect(policyDigest(snapshot), 'Recovery in about 2 days 5 hours');
    expect(
      coinDelay(snapshot, _partway)!.text,
      'Recovery in about 2 days 5 hours',
    );
  });
}
