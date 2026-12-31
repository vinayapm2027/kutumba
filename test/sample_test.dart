import 'dart:convert';

import 'dart:io';

import 'package:test/test.dart';
import 'package:kutumba/sample.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/record.dart';

void main() {
  final original = FamilyRecord(
    id: newRecordId(),
    kind: RecordKind.deposit,
    values: {
      'name': 'Emergency fund',
      'owner': 'Asha',
      'location': 'Box 1',
      'institution': 'Oak Demo Bank',
      'reference': '0012',
    },
  );
  final base = const Inventory.empty().put(original);
  test('unknown is distinct from zero, and dates and amounts are exact', () {
    expect(money(original['amount'], 'INR'), 'Unknown');
    expect(money('0', 'INR'), '₹0');
    expect(decimalAmount('18,42,600.5'), '1842600.50');
    expect(decimalAmount('1,842,600.00'), '1842600');
    expect(money('1842600.01', 'INR'), '₹18,42,600.01');
    expect(money('1842600.01', 'GBP'), '£1,842,600.01');
    for (final bad in [
      '10.555',
      '-7',
      '2e3',
      '2,50',
      '1,234,56',
      '1.',
      '100000000000000',
    ]) {
      expect(decimalAmount(bad), isNull, reason: bad);
    }
    expect(dayLabel('2028-02-29'), '29 Feb 2028');
    for (final bad in [
      '2027-02-29',
      '2027-13-02',
      '2027-04-31',
      '2027-02-01Z',
    ]) {
      expect(parseDay(bad), isNull);
    }
  });
  test('owner, kind, institution, name and masked digits are searchable', () {
    for (final term in [
      'asha',
      'deposit',
      'ASSET',
      'Oak demo',
      '0012',
      'fund bank',
      'Emergency',
    ]) {
      expect(original.matches(term), isTrue, reason: term);
    }
    expect(original.matches('full number'), isFalse);
    expect(original.reference, '•• 0012');
  });
  test('only valid bounded fields can enter the inventory', () {
    final copy = FamilyRecord.decode(jsonDecode(jsonEncode(original.json)));
    expect(copy.revision, original.revision);
    for (final change in [
      {'owner': ''},
      {'name': ' '},
      {'location': '\n'},
      {'reference': '12345'},
      {'amount': '-20'},
      {'extra': 'secret'},
      {'due': '2028-01-01'},
      {'notes': '1234 1234 1234 1234'},
      {'asOf': '2027-02-30'},
    ]) {
      expect(
        () => FamilyRecord.decode({
          ...original.json,
          'fields': {...original.fields, ...change},
        }),
        throwsFormatException,
      );
    }
    expect(() => base.put(original), throwsStateError);
    expect(() => base.put(FamilyRecord.example), throwsFormatException);
  });
  test(
    'newer revisions and archives survive stale exchanges without clocks',
    () {
      final edit = original.revise(
        values: {...original.fields, 'amount': '15.20'},
      );
      final edited = base.put(edit);
      final archived = edited.put(edit.revise(archive: true));
      expect(archived.combine(base).records.single.archived, isTrue);
      expect(edited.combine(archived).receipt, archived.receipt);
      final restored = archived.put(
        archived.records.single.revise(archive: false),
      );
      expect(restored.combine(archived).records.single.archived, isFalse);
      expect(restored.records.single['amount'], '15.20');
      expect(restored.acknowledged(DateTime(2026)).pending, isFalse);
    },
  );
  test('concurrent edits and edit vs archive preserve both until resolved', () {
    final version = original.revise(
      values: {...original.fields, 'location': 'New box'},
    );
    final left = base.put(version);
    for (final other in [
      original.revise(archive: true),
      original.revise(values: {...original.fields, 'owner': 'Joint'}),
    ]) {
      final right = base.put(other);
      final merged = left.combine(right);
      expect(merged.records, hasLength(2));
      expect(merged.receipt, right.combine(left).receipt);
      expect(merged.combine(left).receipt, merged.receipt);
      expect(() => merged.put(version.revise()), throwsStateError);
      final resolved = merged.put(version.revise(also: merged.records));
      expect(resolved.combine(right).records.single['location'], 'New box');
      expect(resolved.combine(left).receipt, resolved.receipt);
    }
  });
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
