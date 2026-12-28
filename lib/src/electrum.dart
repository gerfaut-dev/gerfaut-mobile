// Server URL helpers: the settings form edits an Electrum server's host,
// port, and TLS separately, while the core stores one `ssl://` or
// `tcp://` URL; and it says when an Esplora address goes in the clear.

/// Parts of an Electrum server URL.
typedef ElectrumParts = ({String host, String port, bool tls});

/// Splits an Electrum URL into host, port, and TLS flag. An IPv6
/// literal is full of colons, so the port is only ever what follows the
/// closing bracket, or the single colon of a name or an IPv4. The host
/// comes back without its brackets; [buildElectrumUrl] puts them back.
/// Anything that reads as neither leaves the port empty rather than
/// guessing one.
ElectrumParts parseElectrumUrl(String url) {
  final text = url.trim();
  final tls = !text.toLowerCase().startsWith('tcp://');
  final rest = text
      .replaceFirst(RegExp(r'^(ssl|tcp)://', caseSensitive: false), '')
      .split(RegExp(r'[/?#]'))
      .first;
  String digits(String? value) =>
      value != null && RegExp(r'^\d+$').hasMatch(value) ? value : '';
  final bracketed = RegExp(r'^\[([^\]]*)\](?::(.*))?$').firstMatch(rest);
  if (bracketed != null) {
    return (host: bracketed[1]!, port: digits(bracketed[2]), tls: tls);
  }
  final colon = rest.indexOf(':');
  // No colon is a bare name; more than one is a bare IPv6, where nothing
  // says where a port would start: the whole of it is the host.
  if (colon < 0 || colon != rest.lastIndexOf(':')) {
    return (host: rest, port: '', tls: tls);
  }
  return (
    host: rest.substring(0, colon),
    port: digits(rest.substring(colon + 1)),
    tls: tls,
  );
}

/// Builds the URL the core expects. A bare IPv6 goes in brackets, or its
/// last group reads as the port; a name typed with its port, a single
/// colon, stays as it is for the core to refuse.
String buildElectrumUrl(String host, String port, bool tls) {
  final name = host.trim();
  final ipv6 = name.indexOf(':') != name.lastIndexOf(':');
  final literal = ipv6 && !name.startsWith('[') ? '[$name]' : name;
  return '${tls ? 'ssl' : 'tcp'}://$literal:${port.trim()}';
}

/// Whether an Esplora address is read over plain HTTP outside Tor: an
/// `http://` server whose host is not a `.onion`, which Tor carries
/// encrypted whatever the scheme. What anything on the path reads is
/// then what an Electrum server without TLS would give it.
bool isPlainHttp(String url) {
  final parsed = Uri.tryParse(url.trim());
  if (parsed == null || parsed.scheme.toLowerCase() != 'http') return false;
  var host = parsed.host.toLowerCase();
  if (host.endsWith('.')) host = host.substring(0, host.length - 1);
  return !host.endsWith('.onion');
}
