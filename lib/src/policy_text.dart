// The words of a policy: the sentence at the top of the page and the
// short digest on the balance card, a branch condition as a tree of
// phrases, one line per timelock, and where each branch stands. Pure
// functions over the core's snapshot, so every wording is tested
// without a widget. The order of the branches and the tone of their
// state are the core's: nothing here sorts or colours.

import 'dart:math' show max, min;

import 'format.dart';
import 'models.dart';

/// Seconds a block takes on average; the basis of every estimate here,
/// the same as the core's.
const int blockSeconds = 600;

/// Seconds left before a countdown ends, or its block count converted
/// when the core gave no time figure. Null when it gave neither.
int? secondsLeft(Remaining remaining) {
  final seconds = remaining.remainingSeconds;
  if (seconds != null) return seconds;
  final blocks = remaining.remainingBlocks;
  return blocks == null ? null : blocks * blockSeconds;
}

// --- the policy in a sentence -------------------------------------------

/// What the policy says, in one or two sentences: "2 of 3 keys sign.",
/// "Key A signs. A recovery key can spend once a coin has waited about
/// 1 year."
String describePolicy(PolicySnapshot snapshot) {
  switch (snapshot.kind) {
    case PolicyKind.address:
      return 'An address has no policy Gerfaut can read.';
    case PolicyKind.singleKey:
      return 'One key signs. Any coin is spendable now.';
    case PolicyKind.multisig:
      final condition = snapshot.branches.firstOrNull?.condition;
      if (condition is ThreshCondition) {
        if (condition.k == condition.n) return 'All ${condition.n} keys sign.';
        if (condition.k == 1) return 'Any of ${condition.n} keys signs.';
        return '${condition.k} of ${condition.n} keys sign.';
      }
      return 'One key signs. Any coin is spendable now.';
    case PolicyKind.miniscript:
      final primaries = snapshot.branches
          .where((b) => b.role == BranchRole.primary)
          .toList();
      final others = snapshot.branches
          .where((b) => b.role != BranchRole.primary)
          .toList();
      final sentences = <String>[
        // The everyday paths read as one sentence while a count says
        // each of them right; one that has to be spelled out parts them.
        if (primaries.every(_counted)) ...[
          if (primaries.isNotEmpty) _primarySentence(primaries, snapshot),
        ] else
          for (final branch in primaries)
            _counted(branch)
                ? _primarySentence([branch], snapshot)
                : _spelledSentence(branch, snapshot),
        for (final branch in others) _pathSentence(branch, snapshot),
      ];
      return sentences.join(' ');
  }
}

/// Whether a count of keys says who can spend on [branch].
bool _counted(PolicyBranch branch) => _keyThreshold(branch.condition) != null;

/// "Key A signs.", "Any 2 of 3 keys sign.", "Key A or Key C signs.",
/// "Key A signs after block 801 432."
String _primarySentence(List<PolicyBranch> branches, PolicySnapshot snapshot) {
  final subjects = <_Subject>[];
  var clause = '';
  for (final branch in branches) {
    final subject = _subjectOf(branch.condition, snapshot);
    if (subject != null) subjects.add(subject);
    // Only the case where every path waits leaves a lock on a primary
    // branch; there is then one primary, and its lock is worth a word.
    if (clause.isEmpty) clause = _lockClause(branch);
  }
  if (subjects.isEmpty) return 'No key signs.';
  final last = subjects.last;
  final text = subjects.map((s) => s.text).join(' or ');
  final verb = last.plural ? 'sign' : 'signs';
  return '$text $verb$clause${_repeatWords(branches, snapshot, text)}.';
}

/// "A recovery key can spend once a coin has waited about 1 year.",
/// "Any 2 of 3 emergency keys can spend after block 900 000."
String _pathSentence(PolicyBranch branch, PolicySnapshot snapshot) {
  final threshold = _keyThreshold(branch.condition);
  if (threshold == null || branch.state is NeedsPreimage) {
    return _spelledSentence(branch, snapshot);
  }
  final subject = _pathSubject(branch, threshold);
  final repeats = _repeatWords([branch], snapshot, subject);
  return '$subject can spend${_lockClause(branch)}$repeats.';
}

/// The keys of a path, named by the path's role: "A recovery key",
/// "Both emergency keys", "Any 2 of 3 recovery keys", "Another key".
String _pathSubject(PolicyBranch branch, (int, int) threshold) {
  final (k, n) = threshold;
  final role = switch (branch.role) {
    BranchRole.recovery => 'recovery',
    BranchRole.emergency => 'emergency',
    BranchRole.primary => 'primary',
    BranchRole.other => 'other',
  };
  if (n == 1) {
    return branch.role == BranchRole.other
        ? 'Another key'
        : '${role == 'emergency' ? 'An' : 'A'} $role key';
  }
  if (k == n) return n == 2 ? 'Both $role keys' : 'All $n $role keys';
  if (k == 1) return 'Any of $n $role keys';
  return 'Any $k of $n $role keys';
}

/// The threshold of keys a condition comes down to, once its locks and
/// secrets are set aside: `(1, 1)` for a lone key, `(2, 3)` for a
/// threshold of three keys behind a lock. Null when no short phrase
/// says it right: no key at all, or a threshold that is not alone in
/// carrying what the branch needs.
(int, int)? _keyThreshold(PolicyCondition condition) {
  switch (condition) {
    case KeyCondition():
      return (1, 1);
    case ThreshCondition(:final k, :final n, :final items):
      if (items.every((item) => item is KeyCondition)) {
        return k == n ? _allOf(items) : (k, n);
      }
      if (k != n) return null;
      final members = [
        for (final item in items)
          if (item is KeyCondition || item is ThreshCondition) item,
      ];
      if (members.length == 1) return _keyThreshold(members.single);
      if (members.isEmpty || members.any((item) => item is ThreshCondition)) {
        return null;
      }
      return _allOf(members);
    case AfterCondition() || OlderCondition() || PreimageCondition():
      return null;
  }
}

/// Keys that must all sign, each counted once: one named twice is still
/// one key to hold.
(int, int) _allOf(List<PolicyCondition> keys) {
  final count = {for (final key in keys) ..._keysOf(key)}.length;
  return (count, count);
}

/// Adds to [repeated] the keys a threshold of [condition] names more
/// than once, each with the most times one threshold names it. The same
/// extended key at two places is two keys to miniscript and one person
/// to the user.
void _countRepeats(PolicyCondition condition, Map<String, int> repeated) {
  if (condition is! ThreshCondition) return;
  final counts = <String, int>{};
  for (final item in condition.items) {
    if (item is KeyCondition) {
      counts[item.keyId] = (counts[item.keyId] ?? 0) + 1;
    }
  }
  for (final MapEntry(:key, :value) in counts.entries) {
    if (value > max(1, repeated[key] ?? 0)) repeated[key] = value;
  }
  for (final item in condition.items) {
    _countRepeats(item, repeated);
  }
}

/// What a sentence adds after a threshold that repeats a key, in the
/// core's words: ", Key A counted twice", or ", counted twice" when the
/// subject is that key's own name. Empty when none repeats.
String _repeatWords(
  List<PolicyBranch> branches,
  PolicySnapshot snapshot,
  String subject,
) {
  final repeated = <String, int>{};
  for (final branch in branches) {
    _countRepeats(branch.condition, repeated);
  }
  final phrases = <String>[];
  for (final MapEntry(:key, :value) in repeated.entries) {
    final label = _keyLabel(key, snapshot);
    final times = value == 2 ? 'twice' : '$value times';
    phrases.add(label == subject ? 'counted $times' : '$label counted $times');
  }
  return phrases.isEmpty ? '' : ', ${_join(phrases, 'and')}';
}

/// The locks along the "and"s of a branch's condition: those no other
/// way of meeting it goes around. `required` says less, that a lock
/// holds the branch back: two locks either of which is enough both
/// carry it. The core lists the locks of a branch in the order its
/// condition names them, and that place tells them apart.
List<PolicyTimelock> _lockedTogether(PolicyBranch branch) {
  final together = <bool>[];
  void walk(PolicyCondition condition, {required bool bound}) {
    switch (condition) {
      case AfterCondition() || OlderCondition():
        together.add(bound);
      case ThreshCondition(:final k, :final n, :final items):
        for (final item in items) {
          walk(item, bound: bound && k == n);
        }
      case KeyCondition() || PreimageCondition():
        break;
    }
  }

  walk(branch.condition, bound: true);
  return [
    for (final (position, lock) in branch.timelocks.indexed)
      if (position < together.length && together[position]) lock,
  ];
}

/// " once a coin has waited about 1 year", " after block 801 432",
/// " after Mar 17, 2030 and once a coin has waited about 14 hours".
/// Empty when no lock holds every way of meeting the branch back.
String _lockClause(PolicyBranch branch) {
  final clauses = [
    for (final lock in _lockedTogether(branch))
      switch (lock.lock) {
        RelativeTimelock(:final lock) => _waitClause(lock),
        AbsoluteTimelock(:final lock) => 'after ${_absoluteWords(lock)}',
      },
  ];
  return clauses.isEmpty ? '' : ' ${_join(clauses, 'and')}';
}

/// "once a coin has waited about 1 year".
String _waitClause(RelativeLock lock) =>
    'once a coin has waited ${formatDuration(_lockSeconds(lock))}';

int _lockSeconds(RelativeLock lock) => switch (lock) {
  BlocksLock(:final blocks) => blocks * blockSeconds,
  SecondsLock(:final seconds) => seconds,
};

/// "block 801 432", "Mar 17, 2030".
String _absoluteWords(AbsoluteLock lock) => switch (lock) {
  HeightLock(:final height) => 'block ${groupThousands('$height')}',
  TimeLock(:final unix) => formatDate(unix),
};

class _Subject {
  const _Subject(this.text, {required this.plural});

  final String text;
  final bool plural;
}

/// Who signs on a branch: "Key A", "Keys A and B", "Any 2 of 3 keys".
/// Null when no short phrase says it right.
_Subject? _subjectOf(PolicyCondition condition, PolicySnapshot snapshot) {
  final threshold = _keyThreshold(condition);
  if (threshold == null) return null;
  final (k, n) = threshold;
  if (k == n) return _keyList(_keysOf(condition), snapshot);
  // One key out of several signs alone: the subject is singular.
  if (k == 1) return _Subject('Any of $n keys', plural: false);
  return _Subject('Any $k of $n keys', plural: true);
}

/// The keys a condition names, each once, in the order it first names
/// them.
Set<String> _keysOf(PolicyCondition condition) => switch (condition) {
  KeyCondition(:final keyId) => {keyId},
  ThreshCondition(:final items) => {for (final item in items) ..._keysOf(item)},
  _ => const {},
};

/// "Key A", "Keys A and B", "Keys A, B and C".
_Subject _keyList(Set<String> keys, PolicySnapshot snapshot) {
  if (keys.length == 1) {
    return _Subject(_keyLabel(keys.single, snapshot), plural: false);
  }
  final letters = [
    for (final key in keys)
      _keyLabel(key, snapshot).replaceFirst(RegExp(r'^Key '), ''),
  ];
  return _Subject('Keys ${_join(letters, 'and')}', plural: true);
}

String _keyLabel(String keyId, PolicySnapshot snapshot) =>
    snapshot.keyById(keyId)?.label ?? keyId;

/// "a", "a and b", "a, b and c".
String _join(List<String> items, String word) {
  if (items.length < 2) return items.firstOrNull ?? '';
  final head = items.sublist(0, items.length - 1).join(', ');
  return '$head $word ${items.last}';
}

// --- a path spelled out -------------------------------------------------
//
// What no count of keys says right is written out, in the desktop app's
// words.

/// "Key B and (Key C or Key D) can spend once a coin has waited about 1
/// year.", "Key B can spend with the secret behind a sha256 hash."
String _spelledSentence(PolicyBranch branch, PolicySnapshot snapshot) {
  final condition = branch.condition;
  final clauses = [
    for (final lock in _lockedTogether(branch)) _datedClause(lock),
    if (branch.state is NeedsPreimage) ..._secretClauses(condition),
  ];
  final rest = _withoutClauses(condition);
  final subject =
      _subjectOf(condition, snapshot)?.text ??
      (rest == null ? 'Anyone' : _capitalize(_phrase(rest, snapshot)));
  final tail = clauses.isEmpty ? '' : ' ${_join(clauses, 'and')}';
  return '$subject can spend$tail${_repeatWords([branch], snapshot, subject)}.';
}

String _capitalize(String text) =>
    '${text.substring(0, 1).toUpperCase()}${text.substring(1)}';

/// A lock with where the chain stands against it: "after block 801 432,
/// about 10 days from now", "now that block 801 432 has passed".
String _datedClause(PolicyTimelock timelock) {
  switch (timelock.lock) {
    case RelativeTimelock(:final lock):
      return _waitClause(lock);
    case AbsoluteTimelock(:final lock):
      final at = _absoluteWords(lock);
      switch (timelock.state) {
        case UnlockedLock():
          return 'now that $at has passed';
        case LockedLock(:final remaining):
          final seconds = secondsLeft(remaining);
          return seconds == null
              ? 'after $at'
              : 'after $at, ${formatDuration(seconds)} from now';
        case PerCoinLock() || NoCoinsLock():
          return 'after $at';
      }
  }
}

/// The secrets a branch cannot be spent without: those along its
/// "and"s, like the locks the clauses state.
List<String> _secretClauses(PolicyCondition condition) => switch (condition) {
  PreimageCondition() => ['with ${_secretWords(condition)}'],
  ThreshCondition(:final k, :final n, :final items) when k == n => [
    for (final item in items) ..._secretClauses(item),
  ],
  _ => const [],
};

String _secretWords(PreimageCondition condition) =>
    'the secret behind a ${condition.hash} hash';

/// The condition without what the clauses state: the locks and secrets
/// along its "and"s. A lock under a threshold that can be met without it
/// stays. Null when nothing is left, for a path with no key at all.
PolicyCondition? _withoutClauses(PolicyCondition condition) {
  switch (condition) {
    case KeyCondition():
      return condition;
    case AfterCondition() || OlderCondition() || PreimageCondition():
      return null;
    case ThreshCondition(:final k, :final n, :final items):
      if (k != n) return condition;
      final kept = [for (final item in items) ?_withoutClauses(item)];
      if (kept.length < 2) return kept.firstOrNull;
      return ThreshCondition(k: kept.length, n: kept.length, items: kept);
  }
}

/// A condition on one line, a threshold inside another in parentheses:
/// "Key B and (any 2 of Key C, Key D, Key E)".
String _phrase(PolicyCondition condition, PolicySnapshot snapshot) {
  switch (condition) {
    case KeyCondition(:final keyId):
      return _keyLabel(keyId, snapshot);
    case AfterCondition(:final lock):
      return '${_absoluteWords(lock)} or later';
    case OlderCondition(lock: BlocksLock(:final blocks)):
      return 'a wait of ${formatBlocks(blocks)}';
    case OlderCondition(lock: SecondsLock(:final seconds)):
      return 'a wait of ${formatDuration(seconds)}';
    case PreimageCondition():
      return _secretWords(condition);
    case ThreshCondition(:final k, :final n, :final items):
      final parts = [
        for (final item in items)
          item is ThreshCondition
              ? '(${_phrase(item, snapshot)})'
              : _phrase(item, snapshot),
      ];
      if (k == n) return _join(parts, 'and');
      if (k == 1) return _join(parts, 'or');
      return 'any $k of ${parts.join(', ')}';
  }
}

// --- the digest on the balance card -------------------------------------

/// The policy in a few words for the balance card: "Single key", "2 of
/// 3 keys", "Recovery in about 142 days".
String policyDigest(PolicySnapshot snapshot) {
  switch (snapshot.kind) {
    case PolicyKind.address:
      return 'Watched address';
    case PolicyKind.singleKey:
      return 'Single key';
    case PolicyKind.multisig:
      final condition = snapshot.branches.firstOrNull?.condition;
      if (condition is ThreshCondition) {
        if (condition.k == 1) return 'Any of ${condition.n} keys';
        return '${condition.k} of ${condition.n} keys';
      }
      return 'Single key';
    case PolicyKind.miniscript:
      final branch = digestBranch(snapshot);
      if (branch == null) return 'No spending path';
      final name = _digestName(branch);
      return switch (branch.state) {
        SpendableNow() =>
          '$name ${branch.role == BranchRole.primary ? 'now' : 'open'}',
        LockedBranch(:final until) => _lockedDigest(name, branch, until),
        PerCoinBranch(
          :final next,
          :final unlocked,
          :final waiting,
          :final locked,
        ) =>
          next != null
              ? _inDuration(name, next)
              : unlocked > 0
              ? '$name ${branch.role == BranchRole.primary ? 'now' : 'open'}'
              : waiting > 0
              ? '$name waiting for a block'
              : branch.role != BranchRole.primary
              ? name
              // "Spendable" alone would say coins can move: only an
              // unlocked one says that.
              : locked > 0
              ? '$name locked'
              : 'No coins yet',
        NoCoinsBranch() => switch (_lockDuration(branch)) {
          final int seconds => '$name after ${formatDuration(seconds)}',
          null => '$name locked',
        },
        NeedsPreimage() => 'Needs a secret',
      };
  }
}

/// The branch the digest speaks of: the nearest timelocked path, the
/// one the card is asked about, or failing one the primary path, which
/// then says where it stands itself. Null for a policy that is not
/// miniscript, or that has no branch.
PolicyBranch? digestBranch(PolicySnapshot snapshot) {
  if (snapshot.kind != PolicyKind.miniscript) return null;
  final branches = snapshot.branches;
  return branches.where((b) => b.role == BranchRole.recovery).firstOrNull ??
      branches.where((b) => b.role != BranchRole.primary).firstOrNull ??
      branches.firstOrNull;
}

/// The word the digest opens with: "Spendable", "Recovery", or the
/// label of a path with no role of its own.
String _digestName(PolicyBranch branch) => switch (branch.role) {
  BranchRole.primary => 'Spendable',
  BranchRole.recovery => 'Recovery',
  BranchRole.emergency => 'Emergency',
  BranchRole.other => branch.label,
};

/// Where one coin stands on the branch the digest speaks of, in the
/// digest's own words.
class CoinDelay {
  const CoinDelay({required this.text, required this.tone, required this.open});

  /// "Recovery in about 142 days", "Recovery open", "Spendable now".
  final String text;

  /// The core's tone for this coin, never worked out here.
  final BranchTone tone;

  /// Whether the branch can spend the coin now: the one state a check
  /// stands for rather than a clock.
  final bool open;
}

/// Where the coin [outpoint] (`txid:vout`) stands on the branch the
/// digest speaks of, so that its row and the balance card say one
/// thing; null when there is no such branch or it reads no standing for
/// this coin (no timelock, a hash to reveal, a coin it does not know).
CoinDelay? coinDelay(PolicySnapshot snapshot, String outpoint) {
  final branch = digestBranch(snapshot);
  // A primary path open now is all the digest says of a wallet with no
  // later path: every coin stands there, nothing to add on a row.
  if (branch == null ||
      (branch.role == BranchRole.primary && branch.state is SpendableNow)) {
    return null;
  }
  final coin = branch.coin(outpoint);
  if (coin == null) return null;
  final name = _digestName(branch);
  final text = switch (coin.state) {
    UnlockedCoin() =>
      '$name ${branch.role == BranchRole.primary ? 'now' : 'open'}',
    LockedCoin(:final until) => _lockedDigest(name, branch, until),
    // The count starts once the coin is in a block: the whole lock is
    // still ahead of it, as on a wallet with no coin yet. Unless an
    // absolute lock the branch needs still stands, which may keep the
    // coin longer by a span the core does not give.
    WaitingCoin() => switch (_absoluteAhead(branch)
        ? null
        : _lockDuration(branch)) {
      final int seconds => '$name after ${formatDuration(seconds)}',
      null => '$name waiting for a block',
    },
  };
  return CoinDelay(
    text: text,
    tone: coin.tone,
    open: coin.state is UnlockedCoin,
  );
}

/// "Recovery in about 142 days", or "Recovery locked" when the nearest
/// coin's count is unknown: that it waits is known, for how long is not.
String _inDuration(String name, Remaining remaining) {
  final seconds = secondsLeft(remaining);
  if (seconds == null) return '$name locked';
  return '$name in ${formatDuration(seconds)}';
}

/// "Spendable in about 10 days", or "Spendable after block 900 000"
/// when nothing counts down: a wallet that has never synced knows the
/// lock stands, not how far off it is.
String _lockedDigest(String name, PolicyBranch branch, Remaining until) {
  final seconds = secondsLeft(until);
  if (seconds != null) return '$name in ${formatDuration(seconds)}';
  final lock = _absoluteLockText(branch);
  return lock == null ? '$name locked' : '$name after $lock';
}

/// "block 900 000" or "Mar 17, 2030": the first absolute lock no way of
/// meeting the branch goes around, in words; null when it has none.
String? _absoluteLockText(PolicyBranch branch) {
  for (final lock in _lockedTogether(branch)) {
    if (lock.lock case AbsoluteTimelock(:final lock)) {
      return _absoluteWords(lock);
    }
  }
  return null;
}

/// Whether a required absolute lock of the branch still stands.
bool _absoluteAhead(PolicyBranch branch) => branch.timelocks.any(
  (lock) =>
      lock.required &&
      lock.lock is AbsoluteTimelock &&
      lock.state is! UnlockedLock,
);

/// The longest relative lock every coin of a branch has to wait, in
/// seconds: the wait that decides when one of them opens. Null without
/// one, and when another lock can open the branch in its place: which
/// of the two a coin waits for is not known here.
int? _lockDuration(PolicyBranch branch) {
  final together = _lockedTogether(branch);
  if (branch.timelocks.any((l) => l.required && !together.contains(l))) {
    return null;
  }
  final waits = [
    for (final lock in together)
      if (lock.lock case RelativeTimelock(:final lock)) _lockSeconds(lock),
  ];
  return waits.isEmpty ? null : waits.reduce(max);
}

// --- conditions ---------------------------------------------------------

/// A condition as a phrase, with the parts of a nested threshold as
/// its own lines, one level in.
class ConditionLine {
  const ConditionLine(this.text, {this.children = const []});

  final String text;
  final List<ConditionLine> children;
}

/// The condition of a branch in words: "Any 2 of Key A, Key B, Key C",
/// "Key B and a wait of 52 560 blocks". A threshold holding
/// another threshold becomes a heading, "Any 2 of:", over one line per
/// part.
ConditionLine describeCondition(
  PolicyCondition condition,
  PolicySnapshot snapshot,
) {
  if (condition is! ThreshCondition) {
    return ConditionLine(_noun(condition, snapshot));
  }
  final ThreshCondition(:k, :n, :items) = condition;
  final nested = items.any((item) => item is ThreshCondition);
  if (nested) {
    return ConditionLine(
      k == n
          ? 'All of:'
          : k == 1
          ? 'Any of:'
          : 'Any $k of:',
      children: [for (final item in items) describeCondition(item, snapshot)],
    );
  }
  final nouns = [for (final item in items) _noun(item, snapshot)];
  if (k == n) return ConditionLine(_join(nouns, 'and'));
  if (k == 1) return ConditionLine('Any of ${nouns.join(', ')}');
  return ConditionLine('Any $k of ${nouns.join(', ')}');
}

/// A condition as a noun phrase, for use inside a list.
String _noun(PolicyCondition condition, PolicySnapshot snapshot) {
  return switch (condition) {
    KeyCondition(:final keyId) => _keyLabel(keyId, snapshot),
    ThreshCondition() => describeCondition(condition, snapshot).text,
    PreimageCondition(:final hash) => 'the preimage of a $hash hash',
    AfterCondition(lock: HeightLock(:final height)) =>
      'block ${groupThousands('$height')} reached',
    AfterCondition(lock: TimeLock(:final unix)) =>
      '${formatDate(unix)} reached',
    OlderCondition(lock: BlocksLock(:final blocks)) =>
      'a wait of ${formatBlocks(blocks)}',
    OlderCondition(lock: SecondsLock(:final seconds)) =>
      'a wait of ${formatDuration(seconds)}',
  };
}

// --- timelocks ----------------------------------------------------------

/// One timelock on one line: "52 560 blocks after the coin arrives ≈
/// 1 year", "block 801 432 ≈ in 10 days", "after Mar 17, 2030". A lock
/// the branch can do without ends in "(optional)". The "≈" is the
/// hedge: an estimate said as "about" behind it would be hedged twice.
String describeTimelock(PolicyTimelock timelock) {
  final text = switch (timelock.lock) {
    RelativeTimelock(lock: BlocksLock(:final blocks)) =>
      '${formatBlocks(blocks)} after the coin arrives '
          '≈ ${formatDuration(blocks * blockSeconds, hedge: false)}',
    RelativeTimelock(lock: SecondsLock(:final seconds)) =>
      '${formatDuration(seconds)} after the coin arrives',
    AbsoluteTimelock(lock: HeightLock(:final height)) => _absolute(
      'block ${groupThousands('$height')}',
      timelock.state,
    ),
    AbsoluteTimelock(lock: TimeLock(:final unix)) => _absolute(
      'after ${formatDate(unix)}',
      timelock.state,
    ),
  };
  return timelock.required ? text : '$text (optional)';
}

/// An absolute lock with where the chain stands against it.
String _absolute(String lock, LockState state) {
  switch (state) {
    case UnlockedLock():
      return '$lock · passed';
    case LockedLock(:final remaining):
      final seconds = secondsLeft(remaining);
      if (seconds == null) return lock;
      return '$lock ≈ in ${formatDuration(seconds, hedge: false)}';
    case PerCoinLock() || NoCoinsLock():
      return lock;
  }
}

// --- branch state -------------------------------------------------------

/// How a branch's pill looks: the core's tone, and for a neutral one
/// the glyph its state calls for.
enum StateTone {
  /// Spendable now: the core's confirmed.
  open,

  /// Opens within the threshold of the timelock alerts: the core's
  /// pending.
  soon,

  /// The last stretch before it opens: the core's imminent.
  verySoon,

  /// Locked, further off than that, or for a time nobody knows yet.
  far,

  /// Nothing to count from: no coin, or a coin still in the mempool.
  idle,

  /// A hash preimage is needed; nothing here can say whether it is at
  /// hand.
  secret,
}

/// The look of a branch's pill: the colour the core gave it, and for a
/// neutral one, whether it waits for a time, for a coin, or for a secret.
StateTone _lookOf(PolicyBranch branch) => switch (branch.tone) {
  BranchTone.confirmed => StateTone.open,
  BranchTone.pending => StateTone.soon,
  BranchTone.imminent => StateTone.verySoon,
  BranchTone.neutral => switch (branch.state) {
    NoCoinsBranch() || PerCoinBranch(next: null) => StateTone.idle,
    NeedsPreimage() => StateTone.secret,
    _ => StateTone.far,
  },
};

/// The step of a wait that is near, in a word; null for one further off
/// and for a path that is open.
String? stepWord(StateTone tone) => switch (tone) {
  StateTone.soon => 'Soon',
  StateTone.verySoon => 'Very soon',
  _ => null,
};

/// What stands under a branch's pill, on the way to its opening.
sealed class Countdown {
  const Countdown();
}

/// The coin that opens first, and how long it still waits.
class NextCoinCountdown extends Countdown {
  const NextCoinCountdown({
    required this.left,
    required this.blocks,
    required this.date,
    required this.progress,
    required this.refresh,
  });

  /// "≈ 12 days left".
  final String left;

  /// "1 728 blocks"; null for a wait counted in time alone.
  final String? blocks;

  /// The estimated day it opens.
  final String? date;

  /// The share of the wait behind it, 0 to 1. Null when a fixed height
  /// or date decides: that wait has no start to measure from.
  final double? progress;

  /// Whether to say how to start the wait over: once it is near, and
  /// only where moving the coin does it.
  final bool refresh;
}

/// A fixed height or date, the same for every coin.
class FixedCountdown extends Countdown {
  const FixedCountdown({required this.date});

  /// The estimated day it comes.
  final String date;
}

/// A coin waits, for a time nobody knows before the first sync.
class UnknownCountdown extends Countdown {
  const UnknownCountdown();
}

/// Every coin has done its wait.
class CountdownOver extends Countdown {
  const CountdownOver();
}

/// Where a branch stands: its pill, and what is said under it.
class BranchStatus {
  const BranchStatus(this.tone, this.label, {this.waiting, this.countdown});

  final StateTone tone;

  /// "Spendable now", "In 1 432 blocks ≈ 10 days", "3 of 5 coins
  /// unlocked", "No coins yet".
  final String label;

  /// The coins whose lock has run out and that the next block opens:
  /// "2 waiting for a block". Null when there is none.
  final String? waiting;

  /// What is left before it opens; null when nothing counts down.
  final Countdown? countdown;
}

/// The state of a branch as its pill says it.
BranchStatus describeBranchState(PolicyBranch branch) {
  final tone = _lookOf(branch);
  switch (branch.state) {
    case SpendableNow():
      return BranchStatus(tone, 'Spendable now');
    case NoCoinsBranch():
      return BranchStatus(tone, 'No coins yet');
    case NeedsPreimage():
      return BranchStatus(tone, 'Needs a secret');
    case LockedBranch(:final until):
      // A wallet that never synced has no tip to count from: the lock
      // stands, for a time nobody knows yet.
      if (!_known(until)) return BranchStatus(tone, 'Locked');
      return BranchStatus(
        tone,
        'In ${remainingWords(until)}',
        countdown: switch (_dateOf(until)) {
          null => null,
          final date => FixedCountdown(date: date),
        },
      );
    case PerCoinBranch(
      :final unlocked,
      :final waiting,
      :final next,
      :final total,
    ):
      // Counted the same way whatever the number of coins, one
      // included, as the desktop app counts them. The pill keeps to the
      // count: how long the next coin waits is the countdown's to say,
      // and the coins a block away have a line of their own.
      return BranchStatus(
        tone,
        '${groupThousands('$unlocked')} of ${groupThousands('$total')} '
        '${total == 1 ? 'coin' : 'coins'} unlocked',
        waiting: waiting > 0
            ? '${groupThousands('$waiting')} waiting for a block'
            : null,
        countdown: next == null
            ? (tone == StateTone.open ? const CountdownOver() : null)
            : _nextCoin(branch, next),
      );
  }
}

/// The countdown of the coin that opens first.
Countdown _nextCoin(PolicyBranch branch, Remaining next) {
  // Before the first sync there is no tip to count the coin from: that
  // it waits is known, for how long is not yet. No figure, no bar.
  if (!_known(next)) return const UnknownCountdown();
  final wait = branch.wait;
  final seconds = next.remainingSeconds;
  final blocks = next.remainingBlocks;
  return NextCoinCountdown(
    left: _leftWords(next),
    // Without a time, the blocks are already the figure.
    blocks: blocks == null || seconds == null ? null : formatBlocks(blocks),
    date: _dateOf(next),
    progress: wait == null || seconds == null
        ? null
        : ((wait.totalSeconds - seconds) / wait.totalSeconds).clamp(0.0, 1.0),
    refresh:
        wait != null &&
        wait.restartable &&
        (branch.tone == BranchTone.pending ||
            branch.tone == BranchTone.imminent),
  );
}

/// What is left, on its own: "≈ 70 days left", "Under a minute left".
/// In blocks when the time is not known.
String _leftWords(Remaining remaining) {
  final seconds = remaining.remainingSeconds;
  if (seconds == null) {
    final blocks = remaining.remainingBlocks;
    return blocks == null
        ? 'Unknown time left'
        : '${formatBlocks(blocks)} left';
  }
  final words = formatDuration(seconds, hedge: false);
  return words.startsWith('under')
      ? '${words.replaceFirst('u', 'U')} left'
      : '≈ $words left';
}

/// The share of a wait that is not over, as it is written: "67%", "<1%"
/// once a block has counted. It stops at 99: the hundredth is the
/// opening itself.
String waitShare(double progress) => progress > 0 && progress < 0.01
    ? '<1%'
    : '${min(99, (progress * 100).round())}%';

/// Whether any figure of a countdown is known.
bool _known(Remaining remaining) =>
    remaining.remainingBlocks != null ||
    remaining.remainingSeconds != null ||
    remaining.unlocksAtUnix != null;

/// "1 432 blocks ≈ 10 days" when the figure is in blocks, "10 days"
/// when it is in time alone. The "≈" is the hedge, and an estimate
/// without one goes bare too, as on the desktop.
String remainingWords(Remaining remaining) {
  final seconds = remaining.remainingSeconds;
  final time = seconds == null ? null : formatDuration(seconds, hedge: false);
  final blocks = remaining.remainingBlocks;
  if (blocks != null) {
    return time == null
        ? formatBlocks(blocks)
        : '${formatBlocks(blocks)} ≈ $time';
  }
  return time ?? 'an unknown time';
}

String? _dateOf(Remaining remaining) {
  final at = remaining.unlocksAtUnix;
  return at == null ? null : formatDate(at);
}
