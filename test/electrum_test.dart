// An Electrum address split into the fields of the form and joined back.

import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/src/electrum.dart';

void main() {
  test('an address splits into its host, its port and its TLS', () {
    const cases = {
      'ssl://node.example.org:50002': ('node.example.org', '50002', true),
      'tcp://192.168.1.4:50001': ('192.168.1.4', '50001', false),
      'ssl://node.example.org': ('node.example.org', '', true),
      'ssl://[2001:db8::1]:50002': ('2001:db8::1', '50002', true),
      'tcp://[2001:db8::1]': ('2001:db8::1', '', false),
      // Out of its brackets, nothing says where the port would start.
      'ssl://2001:db8::1': ('2001:db8::1', '', true),
    };
    for (final MapEntry(key: url, value: (host, port, tls)) in cases.entries) {
      expect(parseElectrumUrl(url), (host: host, port: port, tls: tls));
    }
  });

  test('an IPv6 goes in brackets, typed with them or not', () {
    expect(
      buildElectrumUrl(' 2001:db8::1 ', '50002', true),
      'ssl://[2001:db8::1]:50002',
    );
    expect(
      buildElectrumUrl('[2001:db8::1]', '50001', false),
      'tcp://[2001:db8::1]:50001',
    );
    expect(
      buildElectrumUrl('node.example.org', '50002', true),
      'ssl://node.example.org:50002',
    );
    // A port typed with the name is not an IPv6: the core refuses it.
    expect(
      buildElectrumUrl('node.example.org:50002', '50002', true),
      'ssl://node.example.org:50002:50002',
    );
  });
}
