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

    test('says so when no reason came', () {
      expect(sentence(''), 'No reason was given.');
      expect(sentence('   '), 'No reason was given.');
    });
  });
}
