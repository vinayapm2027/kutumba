import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kutumba/backup.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/record.dart';
import 'package:kutumba/sample.dart';
import 'package:test/test.dart';

class _TestStore implements FileProtection {
  bool fail = false;
  @override
  Future<Uint8List> open(Uint8List bytes) async {
    if (fail) throw const FileSystemException('Interrupted');
    return bytes;
  }

  @override
  Future<Uint8List> seal(Uint8List bytes) async => bytes;
}

void main() {
  final example = Inventory.sample(
    File(SampleLoan.assetPath).readAsBytesSync(),
  );
  final asset = FamilyRecord(
    id: newRecordId(),
    kind: RecordKind.deposit,
    values: {'name': 'Test deposit', 'owner': 'Asha', 'location': 'Cabinet'},
  );
  final inventory = example.put(asset).acknowledged(DateTime.utc(2026, 12, 15));
  final code = newPaperCode();

  test('A and B open independently and neither file carries the code or readable record', () async {
    final a = await createBackup(inventory, code);
    final b = await createBackup(inventory, code);
    expect(a, isNot(orderedEquals(b)));
    for (final file in [a, b]) {
      expect(latin1.decode(file), isNot(contains('Cabinet')));
      expect(latin1.decode(file), isNot(contains(cleanCode(code))));
      final opened = await openBackup(
        file,
        code.toLowerCase().replaceAll(' ', '-'),
      );
      expect(opened.inventory.receipt, inventory.receipt);
      expect(opened.inventory.lastSync, isNull);
      expect(opened.inventory.pending, isTrue);
      expect(opened.lastSync, inventory.lastSync);
      expect(opened.wasPending, isFalse);
      expect(opened.card, code.split(' ').last);
      expect(opened.inventory.statement, orderedEquals(example.statement!));
    }
  });

  test(
    'rejects a wrong, partial or mistyped card and a damaged or unknown backup',
    () async {
      final small = const Inventory.empty().put(asset);
      final bytes = await createBackup(small, code);
      await expectLater(
        openBackup(bytes, newPaperCode()),
        throwsFormatException,
      );
      await expectLater(
        openBackup(bytes, code.substring(2)),
        throwsA(isA<BadCode>()),
      );
      final typo =
          code.substring(0, code.length - 1) + (code.endsWith('A') ? 'B' : 'A');
      await expectLater(openBackup(bytes, typo), throwsA(isA<BadCode>()));
      final unknown = Uint8List.fromList(bytes)..[7] = 50;
      await expectLater(
        openBackup(unknown, code),
        throwsA(isA<UnsupportedBackup>()),
      );
      for (final offset in [8, 41, 54, bytes.length - 1]) {
        final changed = Uint8List.fromList(bytes);
        changed[offset] ^= 1;
        await expectLater(openBackup(changed, code), throwsFormatException);
      }
      await expectLater(
        openBackup(bytes.sublist(0, bytes.length - 1), code),
        throwsFormatException,
      );
      await expectLater(
        openBackup(Uint8List(maxBackupBytes + 1), code),
        throwsFormatException,
      );
      await expectLater(
        createBackup(const Inventory.empty(), code),
        throwsStateError,
      );
    },
  );

  test('a lost device can restore archived records and competing edits without flattening them', () async {
    final archive = inventory.put(asset.revise(archive: true));
    final edit = inventory.put(
      asset.revise(values: {...asset.fields, 'location': 'Drawer'}),
    );
    final conflict = archive.combine(edit);
    final opened = await openBackup(await createBackup(conflict, code), code);
    expect(opened.wasPending, isTrue);
    expect(opened.conflicts, 1);
    expect(opened.archived, 1);
    expect(opened.inventory.combine(conflict).receipt, conflict.receipt);
  });

  test(
    'verify the staged copy, abort safely on failure and never replace a vault',
    () async {
      final folder = await Directory.systemTemp.createTemp('kutumba-restore');
      addTearDown(() => folder.delete(recursive: true));
      final protection = _TestStore();
      final store = TrialStore(() async => folder, protection);
      final opened = await openBackup(
        await createBackup(inventory, code),
        code,
      );
      protection.fail = true;
      await expectLater(
        store.restoreNew(opened.inventory),
        throwsA(isA<FileSystemException>()),
      );
      expect(folder.listSync(), isEmpty);
      protection.fail = false;
      await store.restoreNew(opened.inventory);
      final restored = await store.read();
      expect(restored.receipt, inventory.receipt);
      expect(restored.pending, isTrue);
      expect(restored.lastSync, isNull);
      await expectLater(store.restoreNew(example), throwsStateError);
      expect((await store.read()).receipt, inventory.receipt);
      final log = BackupCheck(
        restored.receipt,
        DateTime.now(),
        opened.created,
        opened.card,
      );
      await store.saveChecks({'A': log});
      expect((await store.readChecks())['A']!.receipt, inventory.receipt);
      await store.save(inventory.put(asset.revise(archive: true)));
      expect(
        (await store.readChecks())['A']!.receipt,
        isNot((await store.read()).receipt),
      );
    },
  );
}
