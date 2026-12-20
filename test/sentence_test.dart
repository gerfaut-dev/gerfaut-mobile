import 'package:flutter_test/flutter_test.dart';
import 'package:gerfaut/src/sentence.dart';

void main() {
  group('sentence', () {
    test('makes a reason of the core read alone', () {
      expect(
        sentence('network mismatch: this key is for testnet'),
        'Network mismatch: this key is for testnet.',
      );
    });

    test('keeps the stop a reason already ends with', () {
      expect(sentence('the vault is locked.'), 'The vault is locked.');
      expect(sentence('really?'), 'Really?');
      expect(sentence('refused!'), 'Refused!');
    });

    test('trims the reason before it closes it', () {
      expect(sentence('  timed out \n'), 'Timed out.');
    });

    test('keeps the case of a first word that names something', () {
      expect(
        sentence('mempool.space did not answer'),
        'mempool.space did not answer.',
      );
      expect(
        sentence('127.0.0.1:9050 refused the connection'),
        '127.0.0.1:9050 refused the connection.',
      );
      expect(
        sentence('tb1qw508 is not on this network'),
        'tb1qw508 is not on this network.',
      );
      expect(sentence('timed out.'), 'Timed out.');
    });

    test('says so when no reason came', () {
      expect(sentence(''), 'No reason was given.');
      expect(sentence('   '), 'No reason was given.');
    });
  });
}
