/// The core writes its reasons in lower case, without a full stop, to
/// sit inside a longer sentence. Shown on their own, they start with a
/// capital and end with a full stop, as on the desktop. A first word
/// that names something, a host, a path or an address
/// (`mempool.space did not answer`), keeps its case: capitalized, it
/// would no longer be that name.
String sentence(String words) {
  final trimmed = words.trim();
  if (trimmed.isEmpty) return 'No reason was given.';
  final first = trimmed
      .split(RegExp(r'\s'))
      .first
      .replaceFirst(RegExp(r'[.,:;!?]+$'), '');
  final opened = RegExp(r'[./:@\d]').hasMatch(first)
      ? trimmed
      : trimmed[0].toUpperCase() + trimmed.substring(1);
  return RegExp(r'[.!?]$').hasMatch(opened) ? opened : '$opened.';
}
