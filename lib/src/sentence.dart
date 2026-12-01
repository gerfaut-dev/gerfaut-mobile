/// The core writes its reasons in lower case, without a full stop, to
/// sit inside a longer sentence. Shown on their own, they start with a
/// capital and end with a full stop, as on the desktop.
String sentence(String words) {
  final trimmed = words.trim();
  if (trimmed.isEmpty) return 'No reason was given.';
  final capital = trimmed[0].toUpperCase() + trimmed.substring(1);
  return RegExp(r'[.!?]$').hasMatch(capital) ? capital : '$capital.';
}
