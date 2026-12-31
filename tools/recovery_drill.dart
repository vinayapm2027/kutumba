// File-based recovery rehearsal using fictional records and a one-use code.
import 'dart:convert';
import 'dart:io';

import 'package:kutumba/backup.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/document.dart';
import 'package:kutumba/fictional.dart';
import 'package:kutumba/record.dart';
import 'package:kutumba/sample.dart';

Future<void> main() async {
  final fixture = Inventory.sample(
    await File(SampleLoan.assetPath).readAsBytes(),
  );
  final originalImage = practiceImage('Fixed deposit');
  final attachment = cropPicture(originalImage, const Area.all(), [
    const Area(.1, .04, .7, .19),
  ]);
  final deposit = FamilyRecord(
    filing: Filing([imageDigest(originalImage)], image: attachment),
    id: 'a0000000000000000000000000000001',
    kind: RecordKind.deposit,
    values: {
      'name': 'Reserve',
      'owner': 'Asha',
      'location': 'Green folder',
      'institution': 'Oak Demo Bank',
      'reference': '0008',
    },
  );
  final past = FamilyRecord(
    id: 'a0000000000000000000000000000002',
    kind: RecordKind.cash,
    values: {
      'name': 'Old account',
      'owner': 'Joint',
      'location': 'Filing cabinet',
    },
  );
  final issue = FamilyRecord(
    id: 'a0000000000000000000000000000003',
    kind: RecordKind.card,
    values: {
      'name': 'Travel card',
      'owner': 'Joint',
      'location': 'Drawer',
      'paymentAmount': '3500',
      'due': '2027-01-15',
      'amount': '45000',
    },
  );
  final shared = fixture
      .put(deposit)
      .put(past)
      .put(past.revise(archive: true))
      .put(issue);
  final a = shared.put(
    issue.revise(values: {...issue.fields, 'location': 'Shelf'}),
  );
  final b = shared.put(
    issue.revise(values: {...issue.fields, 'location': 'Desk'}),
  );
  final original = a.combine(b).acknowledged(DateTime.utc(2026, 12, 30));
  final newer = original.put(
    deposit.revise(values: {...deposit.fields, 'location': 'New green folder'}),
  );

  final folder = await Directory.systemTemp.createTemp('kutumba-rehearsal-');
  try {
    final code = newPaperCode();
    final fileA = File('${folder.path}/A/trial.kutumba');
    final fileB = File('${folder.path}/B/trial.kutumba');
    await fileA.parent.create();
    await fileB.parent.create();
    await fileA.writeAsBytes(await createBackup(original, code), flush: true);
    await fileA.copy(fileB.path);
    final first = await openBackup(await fileA.readAsBytes(), code);
    if (first.inventory.receipt != original.receipt) {
      throw StateError('First copy could not be verified.');
    }
    final damaged = await fileA.readAsBytes();
    damaged[damaged.length - 1] ^= 1;
    await fileA.writeAsBytes(damaged, flush: true);
    try {
      await openBackup(await fileA.readAsBytes(), code);
      throw StateError('Damaged copy was accepted.');
    } on FormatException {
      stdout.writeln('PASS damaged copy rejected');
    }
    final snapshot = await openBackup(await fileB.readAsBytes(), code);
    final restored = snapshot.inventory;
    if (restored.receipt != original.receipt ||
        snapshot.lastSync != original.lastSync ||
        snapshot.wasPending ||
        !restored.pending ||
        restored.lastSync != null ||
        const Inventory.empty().combine(restored).receipt != original.receipt ||
        restored.combine(restored).receipt != original.receipt ||
        newer.combine(restored).receipt != newer.receipt ||
        snapshot.archived != 1 ||
        snapshot.conflicts != 1 ||
        !SampleLoan.validImage(restored.statement!)) {
      throw StateError('Second copy or merge failed.');
    }
    stdout.writeln('PASS second copy, missing phone, conflicts and newer edit');
    final child = await Process.start('node', ['tools/test-reader.mjs']);
    final out = child.stdout.transform(utf8.decoder).join();
    final errors = child.stderr.drain<void>();
    child.stdin.write(jsonEncode({'code': code, 'path': fileB.path}));
    await child.stdin.close();
    if (await child.exitCode != 0 || await out != 'verified') {
      throw StateError('Independent reader failed.');
    }
    await errors;
    stdout.writeln('PASS independent reader and damage check');
  } finally {
    await folder.delete(recursive: true);
  }
}
