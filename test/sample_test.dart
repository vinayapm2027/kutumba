import 'dart:convert';

import 'dart:io';

import 'package:test/test.dart';
import 'package:kutumba/sample.dart';

void main() {
  test('accepts the exact loan as JSON in any field order', () {
    final fields = SampleLoan.record.entries.toList().reversed;
    final reversed = Map.fromEntries(fields);
    expect(SampleLoan.validRecord(jsonDecode(jsonEncode(reversed))), isTrue);
    expect(SampleLoan.record, {
      'name': 'Joint home loan',
      'bank': 'Grove Demo Bank',
      'reference': '•• 6408',
      'balance': '₹18,42,600',
      'asOf': '29 Jan 2027',
      'instalment': '₹26,400',
      'due': '5 Feb 2027',
      'payment': 'Auto-debit from joint savings •• 1052',
      'location': 'Home file · Blue folder · Section 3',
      'contact': 'Grove Demo Bank · Home loan desk',
    });
  });

  test('rejects missing, changed, extra and wrongly typed fields', () {
    for (final key in SampleLoan.record.keys) {
      final missing = Map.of(SampleLoan.record)..remove(key);
      final changed = Map.of(SampleLoan.record)..[key] = 'changed';
      expect(SampleLoan.validRecord(missing), isFalse, reason: key);
      expect(SampleLoan.validRecord(changed), isFalse, reason: key);
    }
    for (final invalid in <Object?>[
      null,
      'loan',
      [SampleLoan.record],
      {...SampleLoan.record, 'extra': 'text'},
      {...SampleLoan.record, 'balance': 1842600},
      {...SampleLoan.record, 'contact': null},
    ]) {
      expect(SampleLoan.validRecord(invalid), isFalse);
    }
  });

  test('only accepts the complete, unchanged bundled statement', () async {
    final bytes = await File(SampleLoan.assetPath).readAsBytes();
    expect(SampleLoan.validImage(bytes), isTrue);
    expect(SampleLoan.validImage([]), isFalse);
    expect(SampleLoan.validImage(bytes.sublist(1)), isFalse);
    expect(SampleLoan.validImage([...bytes, 0]), isFalse);

    final altered = bytes.toList();
    altered[altered.length ~/ 2] ^= 1;
    expect(SampleLoan.validImage(altered), isFalse);
    final invalidByte = bytes.toList()..[0] += 256;
    expect(SampleLoan.validImage(invalidByte), isFalse);
  });
}
