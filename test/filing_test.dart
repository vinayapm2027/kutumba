import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:kutumba/backup.dart';
import 'package:kutumba/document.dart';
import 'package:kutumba/fictional.dart';
import 'package:kutumba/filing.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/record.dart';
import 'package:kutumba/rupees.dart';

import 'printed_rupee.dart';

import 'package:test/test.dart';

FilingDraft read(String text) => suggestFields(text, confidence: 94);
void main() {
  test('English examples keep all 26 labeled values distinct', () {
    final expected = [
      [
        RecordKind.deposit,
        'Grove Demo Bank',
        '1382',
        '250000',
        '2027-04-10',
        '',
        '',
      ],
      [
        RecordKind.card,
        'Grove Demo Bank',
        '3742',
        '45000',
        '',
        '12800',
        '2027-02-15',
      ],
      [
        RecordKind.loan,
        'Orchard Demo Bank',
        '2468',
        '1842600',
        '2027-01-29',
        '26400',
        '2027-02-05',
      ],
      [
        RecordKind.investment,
        'Orchard Demo Securities',
        '3579',
        '205600',
        '2027-05-18',
        '',
        '',
      ],
      [
        RecordKind.investment,
        'Meadow Demo Mutual Fund',
        '4832',
        '359620',
        '2027-06-20',
        '',
        '',
      ],
      [
        RecordKind.investment,
        'Willow Demo Mutual Fund',
        '7412',
        '148600',
        '',
        '',
        '',
      ],
    ];
    int count = 0;
    for (final (index, lines) in examples.values.indexed) {
      final d = read(lines.join('\n'));
      expect([
        d.kind,
        d['institution'],
        d['reference'],
        d['amount'],
        d['asOf'],
        d['paymentAmount'],
        d['due'],
      ], expected[index]);
      expect(
        d.suggestions.values.every((f) => lines.contains(f.evidence)),
        isTrue,
      );
      count += d.suggestions.length;
    }
    expect(count, 26);
  });

  test('never file limits, minimum payments, original cost, NAV or maturity as current amounts', () {
    for (final text in [
      'Credit Card\nCredit limit INR 30000\nMinimum due Rs 300',
      'Mutual Fund\nInvested amount INR 900\nNAV: ₹28.00\nUnits: 3',
      'Loan\nSanctioned amount: 50000\nRate of interest: 8',
      'Fixed deposit\nMaturity value: 80000',
    ]) {
      expect(read(text)['amount'], isEmpty);
      expect(read(text)['paymentAmount'], isEmpty);
    }
  });
  test(
    'stacked mobile labels need an adjacent, explicit and unambiguous value',
    () {
      final card = read(
        'Credit card\nCard ending 3742.\nTotal outstanding\n₹54,000\nTotal amount due:\nINR 12,800\nDue date\n15 Feb 2027',
      );
      expect(card['amount'], '54000');
      expect(card.suggestions['amount']!.evidence, 'Total outstanding ₹54,000');
      expect(card['reference'], '3742');
      expect(card['paymentAmount'], '12800');
      expect(card['due'], '2027-02-15');
      final fund = read(
        'Mutual fund\nInvested amount\nINR 2,00,000\nCurrent value\nRs. 2,45,000\nAs of\n2027-03-01',
      );
      expect(fund['amount'], '245000');
      expect(fund['asOf'], '2027-03-01');
      for (final extra in [
        '9000',
        'INR 1,11,000\nINR 90,000',
        'Units\nINR 1,000',
        'INR 32,OOO',
        'USD 20',
        '${'x' * 181}\nINR 1,000',
      ]) {
        expect(read('Portfolio\nMarket value\n$extra')['amount'], isEmpty);
      }
      expect(read('Loan\nDue date\n02/03/2027')['due'], isEmpty);
      expect(read('Loan\nDue date\n05 Jan 2027\n06 Jan 2027')['due'], isEmpty);
      expect(read('Loan\nLoan ending 2468.55')['reference'], isEmpty);
    },
  );

  test('a misread rupee sign must never become a leading digit', () {
    final bad = suggestFields(
      'Home loan\nPrincipal outstanding\n%14,59,150\nMonthly EMI 222,300\nDue date 19 May 2027',
      confidence: 99,
    );
    expect(bad['amount'], isEmpty);
    expect(bad['paymentAmount'], isEmpty);
    expect(bad['due'], '2027-05-19');
    expect(bad.notes.join(' '), contains('mistake ₹ for a digit'));
    expect(read('Loan\nMonthly EMI ₹22,300')['paymentAmount'], '22300');
    expect(read('Loan\nMonthly EMI Rs.22,300')['paymentAmount'], '22300');
    expect(read('Loan\nMonthly EMI 22,300 INR')['paymentAmount'], '22300');
    expect(read('Loan\nMonthly EMI 22,300')['paymentAmount'], isEmpty);
    expect(
      read('Loan\nMonthly EMI 2,22,300\nEMI INR 22,300')['paymentAmount'],
      isEmpty,
    );
    expect(read('Portfolio\nCurrent value 95,380')['amount'], isEmpty);
    expect(
      read('Credit Card\nTotal amount due 14,150')['paymentAmount'],
      isEmpty,
    );
  });

  test(
    'recognize detached rupee signs in light and dark images after redaction',
    () {
      for (final dark in [true, false]) {
        final input = printedRupee(dark: dark);
        final jpg = cropPicture(input, const Area.all(), []);
        final strips = rupeeStrips(jpg);
        expect(strips, hasLength(1));
        final region = img.decodeJpg(strips.single)!;
        expect(region.width, greaterThan(120));
        expect(region.height, lessThan(70));
        final redacted = cropPicture(input, const Area.all(), [
          const Area(0, .50, .175, 1),
        ]);
        expect(rupeeStrips(redacted), isEmpty);
      }
      expect(
        rupeeStrips(
          cropPicture(printedRupee(omitBar: true), const Area.all(), []),
        ),
        isEmpty,
      );
      for (final name in examples.keys) {
        expect(
          rupeeStrips(cropPicture(practiceImage(name), const Area.all(), [])),
          isEmpty,
        );
      }
    },
  );
  test('a separate reading must agree exactly, including the first digit', () {
    FilingDraft scan(String row, List<String> amounts, {int confidence = 93}) =>
        suggestFields(
          'Home Loan\n$row',
          confidence: confidence,
          visualAmounts: amounts,
        );
    const values = ['14,59,150', '22,300'];
    final d = scan(
      'Principal outstanding\n%14,59,150\nMonthly EMI 222,300',
      values,
    );
    expect(d['amount'], '1459150');
    expect(
      scan('Principal outstanding\n= 14,59,150', values)['amount'],
      '1459150',
    );
    expect(scan('Loan ending 1234', ['1234'])['reference'], '1234');
    expect(scan('Principal outstanding\n= 14,59,150', [])['amount'], isEmpty);
    expect(d['paymentAmount'], isEmpty);
    expect(d.notes.join(' '), contains('second reading'));
    expect(scan('Monthly EMI 22,300', values)['paymentAmount'], '22300');
    for (final row in [
      'Monthly EMI 22,310',
      'Monthly EMI -22,300',
      'Monthly EMI 22,300 USD',
      'Monthly EMI 22,300\nPaid 22,300',
      'Monthly EMI 222,300',
      'Monthly EMI 22,300.50',
    ]) {
      expect(scan(row, values)['paymentAmount'], isEmpty, reason: row);
    }
    expect(
      scan('Monthly EMI 22,300', values, confidence: 78)['paymentAmount'],
      isEmpty,
    );
    expect(
      scan('Monthly EMI 22,300', ['22,300', '22,300'])['paymentAmount'],
      isEmpty,
    );
    expect(scan('Monthly EMI %22,300', [])['paymentAmount'], isEmpty);
    expect(scan('Interest rate 22,300', values)['paymentAmount'], isEmpty);
  });

  test('single-fund details select only the current amount and reject ambiguous columns', () {
    const details =
        'P&L INR 23,600\nAvg. NAV INR 125.00\nUnits held 1,000\nCur. NAV INR 148.60\nXIRR 14.2%\n';
    expect(read(details).kind, RecordKind.investment);
    expect(read(details)['amount'], isEmpty);
    for (final text in [
      'Current amount: INR 1,48,600',
      'Current amount\n₹1,48,600',
      'Invested amount Current amount\nINR 1,25,000 INR 1,48,600',
      'Current Invested\n₹1,48,600 ₹1,25,000',
    ]) {
      expect(read(details + text)['amount'], '148600', reason: text);
    }
    for (final text in [
      'Invested amount Current amount\nINR 1,25,000',
      'Invested amount Current amount\n1,25,000 1,48,600',
      'Invested amount Current amount\nINR 1,25,000 INR 1,48,600 123',
      'Current amount INR 1,48,600\nCurrent amount INR 2,30,000',
      'Folio No. 12345678\nInvested amount INR 125000',
      'Current amount: 1,48,600',
      'Invested amount Current amount\nRs. 1,25,000 USD 20',
    ]) {
      expect(read(details + text)['amount'], isEmpty, reason: text);
    }
    expect(read('${details}Folio No. 12345678')['reference'], isEmpty);
    expect(read('Current amount INR 1,48,600').kind, isNull);
  });

  test('WebP screenshots are decoded offline and retained as edited JPEGs', () {
    final original = img.Image(width: 68, height: 128);
    img.fill(original, color: img.ColorRgb8(3, 110, 82));
    final webp = img.encodeWebP(original);
    expect(preparePicture(webp).width, 68);
    final copy = cropPicture(webp, const Area.all(), []);
    expect(img.decodeJpg(copy)!.height, 128);
  });

  test('unsupported or ambiguous values are left empty', () {
    for (final text in [
      'Fixed deposit\nPrincipal amount: ₹2,5O,000',
      'Loan\nOutstanding balance: INR 19,400\nPrincipal outstanding: INR 21,400',
      'Credit Card\nCurrent outstanding: £300',
      'Loan\nLoan outstanding: INR 8,20,000\nCredit Card',
      'Investment\nMarket value: ₹1,50,500.057',
      'Investment\nMarket value: 5000 USD',
    ]) {
      expect(read(text)['amount'], isEmpty);
    }
    expect(read('Loan\nDue date: 04/05/2027')['due'], isEmpty);
    expect(read('Loan\nDue date: 31 Feb 2026')['due'], isEmpty);
    expect(read('Loan\nEMI: INR 3,600')['due'], isEmpty);
    expect(
      read(
        'Loan\nNext EMI: ₹12,340.50\nEMI due date: 2027-06-01',
      )['paymentAmount'],
      '12340.50',
    );
    expect(read('Credit card\nCard 1234567890123456')['reference'], isEmpty);
    final d = suggestFields(
      'Loan\nLoan ending 3256\nOutstanding balance: INR 41000\nDue date: 08 Mar 2027',
      confidence: 44,
    );
    expect(d['amount'], isEmpty);
    expect(d['due'], isEmpty);
    expect(d['reference'], isEmpty);
    expect(d['owner'], isEmpty);
  });
  final raw = img.Image(width: 240, height: 160);
  img.fill(raw, color: img.ColorRgb8(255, 255, 255));
  img.fillRect(
    raw,
    x1: 0,
    y1: 0,
    x2: 58,
    y2: 159,
    color: img.ColorRgb8(255, 0, 0),
  );
  raw.textData = {'Comment': 'Fictional metadata to discard'};
  final source = img.encodePng(raw);
  final jpeg = cropPicture(source, const Area(.25, 0, 1, 1), [
    const Area(.4, .3, .8, .7),
  ]);
  final digest = imageDigest(source);
  final photo = Filing([digest], image: jpeg);
  final item = FamilyRecord(
    id: newRecordId(),
    kind: RecordKind.loan,
    values: {
      'owner': 'Joint',
      'name': 'New loan',
      'location': 'Book',
      'reference': '2351',
    },
    filing: photo,
  );
  test('remove cropped pixels, black out inside the surviving area, strip metadata', () {
    expect(preparePicture(source).source, digest);
    expect(latin1.decode(jpeg), isNot(contains('Fictional metadata')));
    final picture = img.decodeJpg(jpeg)!;
    expect([picture.width, picture.height], [180, 160]);
    expect(picture.getPixel(2, 10).g, greaterThan(245));
    expect(picture.getPixel(74, 86).r, lessThan(5));
    expect(picture.getPixel(165, 86).r, greaterThan(245));
    expect(() => preparePicture(Uint8List(256)), throwsFormatException);
    expect(
      () => cropPicture(source, const Area(.5, .4, .3, .4), []),
      throwsFormatException,
    );
  });
  test('manual edits, archive, duplicate sync, and encrypted restore keep one exact attachment', () async {
    final initial = const Inventory.empty().put(item);
    final changed = initial.put(item.revise(archive: true));
    final code = newPaperCode();
    final file = await createBackup(changed, code);
    expect(latin1.decode(file), isNot(contains(digest)));
    final restored = (await openBackup(file, code)).inventory;
    final one = restored.combine(initial).combine(restored).records.single;
    expect(one.archived, isTrue);
    expect(one.filing!.jpeg, orderedEquals(jpeg));
    expect(one.filing!.sources, [digest]);
    expect(read('Loan ending 2351').likely([one]), [one]);
  });
  test('same picture cannot be silently assigned to a second holding', () {
    final other = FamilyRecord(
      id: newRecordId(),
      kind: item.kind,
      values: item.fields,
      filing: Filing([digest]),
    );
    final a = const Inventory.empty().put(item);
    final b = const Inventory.empty().put(other);
    final merged = a.combine(b);
    expect(sharedSourceIds(merged.records), {item.id, other.id});
    expect(merged.receipt, b.combine(a).receipt);
    expect(
      sharedSourceIds(merged.put(other.revise(archive: true)).records),
      isEmpty,
    );
    expect(() => a.put(other), throwsFormatException);
    expect(a.records.single, item);
  });
  test(
    'details only leaves no pixels and detects a stale or damaged attachment',
    () {
      final minimal = item.revise(imported: Filing([digest]));
      final row = jsonDecode(jsonEncode(minimal.json));
      expect(row['filing'].keys, ['sources']);
      expect(FamilyRecord.decode(row).filing!.jpeg, isNull);
      final broken = jsonDecode(jsonEncode(item.json));
      broken['filing']['sha256'] = '0' * 64;
      expect(() => FamilyRecord.decode(broken), throwsFormatException);
      expect(
        () => Inventory.fromPayload({
          'schema': 2,
          'records': [item.json],
        }),
        throwsFormatException,
      );
      expect(
        () => Filing([digest], image: Uint8List.fromList([255, 216, 255, 217])),
        throwsFormatException,
      );
    },
  );
  test('concurrent attachments and edits stay available until one revision is selected', () {
    final initial = const Inventory.empty().put(item);
    final second = imageDigest(jpeg);
    final left = item.revise(imported: Filing([digest, second]));
    final right = item.revise(archive: true);
    final both = initial.put(left).combine(initial.put(right));
    expect(both.records.length, 2);
    final selected = both.put(right.revise(also: [left]));
    expect(
      selected.records.single.filing!.sources,
      containsAll([digest, second]),
    );
    expect(selected.records.single.filing!.jpeg, orderedEquals(jpeg));
  });
}
