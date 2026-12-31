import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:material_ui/material_ui.dart' show FilledButton;
import 'package:kutumba/fictional.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutumba/controller.dart';
import 'package:kutumba/sample.dart';
import 'package:kutumba/record.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/backup.dart';
import 'package:kutumba/backup_io.dart';
import 'package:kutumba/ui.dart';

import 'printed_rupee.dart';

class _FakeFiles extends BackupFiles {
  Uint8List? bytes;
  @override
  bool get usesFiles => false;
  @override
  Future<String?> write(Uint8List value) async {
    bytes = value;
    return 'Saved on test media';
  }

  @override
  Future<Uint8List?> read([File? selected]) async => bytes;
}

class _Trial extends ChangeNotifier implements TrialController {
  @override
  TrialStage stage = TrialStage.home;
  @override
  bool storageFailure = false;
  @override
  bool isHost = false;
  @override
  bool pending = false;
  @override
  Uint8List? statement;
  @override
  bool get hasLoan => statement != null;
  @override
  DateTime? lastSync;
  @override
  String address = '192.168.1.8';
  @override
  String code = '0123 A1B2 C3D4 E5F6';
  @override
  String error = 'Trial interrupted';
  @override
  Inventory inventory = const Inventory.empty();
  @override
  Map<String, BackupCheck> checks = {};
  @override
  Future<bool> restore(Snapshot snapshot) async {
    if (!inventory.isEmpty) return false;
    inventory = snapshot.inventory;
    manual.addAll(inventory.records);
    pending = true;
    show(TrialStage.home);
    return true;
  }

  @override
  Future<bool> recordCheck(String drive, Snapshot snapshot) async {
    checks[drive] = BackupCheck(
      snapshot.inventory.receipt,
      DateTime.now(),
      snapshot.created,
      snapshot.card,
    );
    show(TrialStage.home);
    return true;
  }

  int cancellations = 0;
  final manual = <FamilyRecord>[];
  @override
  List<FamilyRecord> get records => [
    if (hasLoan) FamilyRecord.example,
    ...manual,
  ];
  @override
  Future<bool> saveRecord(FamilyRecord item) async {
    manual.removeWhere((old) => old.id == item.id);
    manual.add(item);
    pending = true;
    show(TrialStage.home);
    return true;
  }

  void show(TrialStage value) {
    stage = value;
    notifyListeners();
  }

  @override
  Future<void> load() async {
    storageFailure = false;
    show(TrialStage.home);
  }

  @override
  Future<void> addSample() async {
    // A one-pixel PNG keeps widget tests independent of files and platforms.
    // The sample tests verify the actual statement asset separately.
    statement = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
      '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    pending = true;
    show(TrialStage.home);
  }

  @override
  Future<void> host() async {
    isHost = true;
    show(TrialStage.hosting);
  }

  @override
  Future<void> join(String input) async {
    address = input;
    isHost = false;
    show(TrialStage.verifying);
  }

  @override
  Future<void> confirm() async => show(TrialStage.transferring);

  @override
  void cancel() {
    cancellations++;
    show(TrialStage.home);
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _write(WidgetTester tester, int index, String value) async {
  final field = find.byType(EditableText).at(index);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _imageAction(WidgetTester tester, String label) async {
  final button = find.ancestor(
    of: find.text(label),
    matching: find.byType(FilledButton),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  final dynamic callback = tester.widget<FilledButton>(button).onPressed;
  await tester.runAsync(() async {
    await callback();
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Image suggestions require selection and confirmation and repeated imports are blocked',
    (tester) async {
      const channel = MethodChannel('kutumba/trial');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pixels = practiceImage('Fixed deposit');
      int calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chooseScreenshot') return pixels;
        expect(call.method, 'readScreenshot');
        expect((call.arguments as Uint8List).take(2), [255, 216]);
        calls++;
        return {
          'text': examples['Fixed deposit']!.join('\n'),
          'confidence': 90,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final c = _Trial();
      await tester.pumpWidget(KutumbaApp(controller: c));
      await _tap(tester, 'File a screenshot');
      await _imageAction(tester, 'Choose local image');
      expect(c.records, isEmpty);
      await _imageAction(tester, 'Read on this phone');
      expect(find.text('Check the suggestions'), findsOneWidget);
      expect(find.textContaining('Save details only.'), findsOneWidget);
      await _tap(tester, 'Balance or value · ₹2,50,000');
      await _tap(tester, 'Keep edited image');
      await _tap(tester, 'Review record');
      expect(c.records, isEmpty);
      await _write(tester, 0, 'Savings');
      await _write(tester, 1, 'Joint');
      await _write(tester, 2, 'Desk');
      await _tap(tester, 'Save record');
      await _tap(tester, 'Go back');
      expect(c.records, isEmpty);
      await _tap(tester, 'Save record');
      await _tap(tester, 'Confirm and save');
      expect(c.records.single['amount'], '250000');
      expect(c.records.single['institution'], isEmpty);
      expect(c.records.single.filing!.jpeg, isNotNull);
      await _tap(tester, 'File a screenshot');
      await _imageAction(tester, 'Choose local image');
      expect(find.text('Already filed'), findsOneWidget);
      expect(c.records, hasLength(1));
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'double reading uses only cropped digits and keeps a details-only preview transient',
    (tester) async {
      const channel = MethodChannel('kutumba/trial');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pixels = printedRupee();
      final sizes = <int>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chooseScreenshot') return pixels;
        expect(call.method, 'readScreenshot');
        sizes.add((call.arguments as Uint8List).length);
        return {
          'text': sizes.length == 1
              ? 'Home Loan\nPrincipal outstanding\n%14,59,150'
              : '14,59,150\n',
          'confidence': 92,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final c = _Trial();
      await tester.pumpWidget(KutumbaApp(controller: c));
      await _tap(tester, 'File a screenshot');
      await _imageAction(tester, 'Choose local image');
      await _imageAction(tester, 'Read on this phone');
      expect(sizes, hasLength(2));
      expect(sizes.last, lessThan(sizes.first));
      await _tap(tester, 'Balance or value · ₹14,59,150');
      await _tap(tester, 'Review record');
      await _tap(tester, 'Check the edited image');
      expect(find.text('Image preview'), findsOneWidget);
      await _tap(tester, 'Back');
      await _write(tester, 0, 'Practice');
      await _write(tester, 1, 'Joint');
      await _write(tester, 2, 'Desk');
      await _tap(tester, 'Save record');
      expect(c.records, isEmpty);
      await _tap(tester, 'Confirm and save');
      expect(c.records.single['amount'], '1459150');
      expect(c.records.single.filing!.jpeg, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a rejected picker source allows another local selection without saving',
    (tester) async {
      const channel = MethodChannel('kutumba/trial');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'chooseScreenshot');
        calls++;
        if (calls == 1) throw PlatformException(code: 'local');
        if (calls == 2) return null;
        return practiceImage('Single fund details');
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final c = _Trial();
      await tester.pumpWidget(KutumbaApp(controller: c));
      await _tap(tester, 'File a screenshot');
      await _imageAction(tester, 'Choose local image');
      expect(
        find.textContaining('Select an allowed image stored'),
        findsOneWidget,
      );
      await _imageAction(tester, 'Choose local image');
      expect(find.text('File a screenshot'), findsOneWidget);
      await _imageAction(tester, 'Choose local image');
      expect(find.text('Choose what to read'), findsOneWidget);
      expect(c.records, isEmpty);
      expect(calls, 3);
    },
  );
  final saved = FamilyRecord(
    id: newRecordId(),
    kind: RecordKind.deposit,
    values: {'name': 'Demo savings', 'owner': 'Joint', 'location': 'Cupboard'},
  );
  testWidgets(
    'Write a portable file, reopen before marking checked and never overwrite a populated phone',
    (tester) async {
      final c = _Trial()..inventory = const Inventory.empty().put(saved);
      c.manual.add(saved);
      final files = _FakeFiles();
      final demo = newPaperCode();
      await tester.pumpWidget(KutumbaApp(controller: c, files: files));
      await _tap(tester, 'Backup & recovery');
      await _tap(tester, 'Make a new paper code');
      expect(find.text('Your paper code'), findsOneWidget);
      await _tap(tester, 'Hide and confirm code');
      await _write(tester, 0, '1234');
      await _tap(tester, 'Save encrypted copy');
      expect(files.bytes, isNull);
      await _tap(tester, 'Cancel and clear');
      await _tap(tester, 'Back up with paper code');
      await _write(tester, 0, demo);
      await _tap(tester, 'Save encrypted copy');
      expect(files.bytes, isNotNull);
      expect(c.checks, isEmpty);
      await _tap(tester, 'Return to backup checks');
      await _tap(tester, 'Open a backup');
      await _write(tester, 0, demo);
      await _tap(tester, 'Verify and preview');
      expect(find.text('Backup preview'), findsOneWidget);
      expect(find.text('Restore to empty phone'), findsNothing);
      await _tap(tester, 'Confirm drive A');
      await _tap(tester, 'Confirm drive');
      expect(c.checks.keys, ['A']);
      expect(
        find.text('1 of 2 drive checks match this inventory'),
        findsOneWidget,
      );
      await _tap(tester, 'Back');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Cold restore requires correct paper code, preview and confirmation',
    (tester) async {
      final c = _Trial();
      final demo = newPaperCode();
      final files = _FakeFiles()
        ..bytes = await createBackup(const Inventory.empty().put(saved), demo);
      await tester.pumpWidget(KutumbaApp(controller: c, files: files));
      await _tap(tester, 'Backup & recovery');
      await _tap(tester, 'Open a backup');
      await _write(tester, 0, newPaperCode());
      await _tap(tester, 'Verify and preview');
      expect(find.textContaining('could not be verified'), findsOneWidget);
      expect(c.records, isEmpty);
      await _write(tester, 0, demo);
      await _tap(tester, 'Verify and preview');
      expect(c.records, isEmpty);
      await _tap(tester, 'Restore to empty phone');
      await _tap(tester, 'Cancel');
      expect(c.records, isEmpty);
      await _tap(tester, 'Restore to empty phone');
      await _tap(tester, 'Restore now');
      await _tap(tester, 'Return to family records');
      expect(find.text('Demo savings'), findsOneWidget);
      expect(c.pending, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Add, find, edit, archive and restore an individually owned asset',
    (tester) async {
      final c = _Trial();
      await tester.pumpWidget(KutumbaApp(controller: c));
      await _tap(tester, 'Add record');
      await _tap(tester, 'Save record');
      expect(find.text('Enter owner'), findsOneWidget);
      expect(c.records, isEmpty);
      await _write(tester, 0, 'Reserve');
      await _write(tester, 1, 'Asha');
      await _write(tester, 2, 'Green folder');
      await _write(tester, 3, 'Oak Demo');
      await _write(tester, 4, '0008');
      await _write(tester, 5, '25,000.50');
      await _tap(tester, 'Save record');
      expect(c.records.single['amount'], '25000.50');
      expect(find.textContaining('25,000'), findsNothing);
      await _write(tester, 0, 'missing');
      expect(find.text('Reserve'), findsNothing);
      await _write(tester, 0, 'asha oak 0008');
      await _tap(tester, 'Reserve');
      expect(find.text('₹25,000.50'), findsOneWidget);
      await _tap(tester, 'Edit record');
      await _write(tester, 2, 'Safe');
      await _tap(tester, 'Save record');
      await _tap(tester, 'Reserve');
      expect(find.text('Safe'), findsOneWidget);
      await _tap(tester, 'Archive record');
      await _tap(tester, 'Confirm');
      await _tap(tester, 'Archived');
      await _tap(tester, 'Reserve');
      await _tap(tester, 'Restore record');
      await _tap(tester, 'Confirm');
      expect(c.records.single.archived, isFalse);
      expect(find.text('Reserve'), findsOneWidget);
    },
  );

  testWidgets(
    'A manually entered card payment comes before the later sample loan',
    (tester) async {
      final c = _Trial();
      await c.addSample();
      await tester.pumpWidget(KutumbaApp(controller: c));
      await _tap(tester, 'Add record');
      await _tap(tester, 'Deposit');
      await _tap(tester, 'Credit card');
      await _write(tester, 0, 'Travel card');
      await _write(tester, 1, 'Joint');
      await _write(tester, 2, 'Red file');
      await _write(tester, 5, '45000');
      await _write(tester, 7, '3500');
      await _write(tester, 8, '2027-02-30');
      await _tap(tester, 'Save record');
      expect(find.textContaining('valid date'), findsOneWidget);
      await _write(tester, 8, '2027-01-01');
      await _write(tester, 9, 'Standing order');
      await _tap(tester, 'Save record');
      expect(find.text('₹3,500'), findsNothing);
      await _tap(tester, 'Start here');
      expect(find.text('₹3,500'), findsOneWidget);
      expect(find.text('₹45,000'), findsNothing);
      expect(find.text('Red file'), findsOneWidget);
      expect(find.text('Standing order'), findsOneWidget);
      expect(find.text(SampleLoan.name), findsOneWidget);
    },
  );

  testWidgets(
    'Large type, shared visibility and review survive a small screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = _Trial();
      final item = FamilyRecord(
        id: newRecordId(),
        kind: RecordKind.deposit,
        values: {'name': 'Trip fund', 'owner': 'Asha', 'location': 'Desk'},
      );
      c.manual.addAll([
        item.revise(archive: true),
        item.revise(values: {...item.fields, 'location': 'Shelf'}),
      ]);
      await tester.pumpWidget(KutumbaApp(controller: c));
      await _tap(tester, 'Review');
      await _tap(tester, 'Trip fund');
      expect(find.text('Desk'), findsOneWidget);
      expect(find.text('Shelf'), findsOneWidget);
      final keep = find.text('Keep this version').last;
      await tester.ensureVisible(keep);
      await tester.pumpAndSettle();
      await tester.tap(keep);
      await tester.pumpAndSettle();
      await _tap(tester, 'Confirm');
      expect(c.records.single['location'], 'Shelf');
      await _tap(tester, 'Add record');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Emergency actions have accessible labels and touch targets', (
    tester,
  ) async {
    final c = _Trial();
    await c.addSample();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await _tap(tester, 'Start here');
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  });

  testWidgets('Emergency view opens the local sample image without sync', (
    tester,
  ) async {
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    expect(find.text('No completed sync yet'), findsOneWidget);
    await _tap(tester, 'Add sample loan');
    expect(find.text('1 change waiting here'), findsOneWidget);
    expect(find.text(SampleLoan.balance), findsNothing);
    await _tap(tester, 'Start here');
    expect(find.text(SampleLoan.instalment), findsOneWidget);
    expect(find.textContaining(SampleLoan.due), findsOneWidget);
    expect(find.text(SampleLoan.location), findsOneWidget);
    expect(find.text(SampleLoan.contact), findsOneWidget);
    await _tap(tester, 'View statement');
    final image = tester.widget<Image>(find.byType(Image)).image as MemoryImage;
    expect(image.bytes, same(c.statement));
    await _tap(tester, 'Back');
    await _tap(tester, 'Back');
    await _tap(tester, SampleLoan.name);
    expect(find.text(SampleLoan.balance), findsOneWidget);
    expect(find.textContaining(SampleLoan.asOf), findsOneWidget);
    expect(c.lastSync, isNull);
  });

  testWidgets('Host can retry and the system back action stops listening', (
    tester,
  ) async {
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await _tap(tester, 'Sync now');
    await _tap(tester, 'Host sync');
    expect(find.text(c.address), findsOneWidget);
    c.show(TrialStage.failure);
    await tester.pump();
    expect(find.text(c.error), findsOneWidget);
    await _tap(tester, 'Try again');
    await _tap(tester, 'Host sync');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(c.stage, TrialStage.home);
    expect(c.cancellations, 2);
    expect(find.text('No completed sync yet'), findsOneWidget);
  });

  testWidgets('Join validates the address and cancels a mismatched code', (
    tester,
  ) async {
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await _tap(tester, 'Sync now');
    await tester.enterText(find.byType(EditableText), '999.1.2.3');
    await _tap(tester, 'Join sync');
    expect(find.textContaining('separated by dots'), findsOneWidget);
    expect(c.stage, TrialStage.home);
    await tester.enterText(find.byType(EditableText), '192.168.1.42');
    await _tap(tester, 'Join sync');
    expect(c.address, '192.168.1.42');
    for (final group in c.code.split(' ')) {
      expect(find.text(group), findsOneWidget);
    }
    await _tap(tester, 'Codes differ · Cancel');
    expect(c.cancellations, 1);
    expect(find.text('Sync complete'), findsNothing);
  });

  testWidgets('Compact display with large text waits for confirmed success', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await _tap(tester, 'Add sample loan');
    await _tap(tester, 'Sync now');
    await _tap(tester, 'Host sync');
    c.show(TrialStage.verifying);
    await tester.pumpAndSettle();
    final confirm = find.text('Codes match');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pump();
    expect(c.stage, TrialStage.transferring);
    expect(find.text('Sync complete'), findsNothing);
    c.lastSync = DateTime(2027, 1, 30, 9, 10);
    c.pending = false;
    c.show(TrialStage.success);
    await tester.pumpAndSettle();
    expect(find.text('Sync complete'), findsOneWidget);
    await _tap(tester, 'Return to family records');
    expect(find.textContaining('Last sync'), findsOneWidget);
    expect(find.text('No changes waiting here'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'A storage failure offers reload instead of an empty record list',
    (tester) async {
      final c = _Trial()..stage = TrialStage.loading;
      await tester.pumpWidget(KutumbaApp(controller: c));
      expect(find.text('Opening family records'), findsOneWidget);
      c.storageFailure = true;
      c.show(TrialStage.failure);
      await tester.pump();
      expect(find.text('Add sample loan'), findsNothing);
      await _tap(tester, 'Reload records');
      expect(find.text('Add sample loan'), findsOneWidget);
    },
  );
}
