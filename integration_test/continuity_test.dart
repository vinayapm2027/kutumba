import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:kutumba/record.dart';
import 'package:kutumba/document.dart';
import 'package:kutumba/statement_reader.dart';

import '../test/printed_rupee.dart';

import 'package:kutumba/fictional.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/backup.dart';
import 'package:kutumba/backup_io.dart';
import 'package:kutumba/main.dart' as app;
import 'package:kutumba/nearby.dart';
import 'package:kutumba/sample.dart';
import 'package:kutumba/ui.dart';

Future<void> _waitFor(WidgetTester tester, String label) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.text(label).evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for "$label".');
}

Future<int> _settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 100),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 15),
);

Future<void> _tap(WidgetTester tester, String label) async {
  await _waitFor(tester, label);
  final target = find.text(label);
  await tester.ensureVisible(target);
  await _settle(tester);
  await tester.tap(target);
  await _settle(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Save, reopen from native storage and read the emergency statement',
    (tester) async {
      app.main();
      await _waitFor(tester, 'Start here');
      if (find.text('Add sample loan').evaluate().isNotEmpty) {
        await _tap(tester, 'Add sample loan');
      }
      await _waitFor(tester, SampleLoan.name);
      final first = tester
          .widget<KutumbaApp>(find.byType(KutumbaApp))
          .controller;
      expect(first.hasLoan, isTrue);

      // Recreate the widget tree and controller. The second instance can only
      // find the loan by reading the file through the native directory channel.
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      app.main();
      await _waitFor(tester, SampleLoan.name);
      final second = tester
          .widget<KutumbaApp>(find.byType(KutumbaApp))
          .controller;
      expect(second, isNot(same(first)));
      expect(SampleLoan.validImage(second.statement!), isTrue);
      await _tap(tester, 'Start here');
      expect(find.text(SampleLoan.instalment), findsOneWidget);
      expect(find.textContaining(SampleLoan.due), findsOneWidget);
      expect(find.text(SampleLoan.location), findsOneWidget);
      expect(find.text(SampleLoan.contact), findsOneWidget);
      await _tap(tester, 'View statement');
      final image =
          tester.widget<Image>(find.byType(Image)).image as MemoryImage;
      expect(SampleLoan.validImage(image.bytes), isTrue);
      await _tap(tester, 'Back');
      await _tap(tester, 'Back');
      await _tap(tester, SampleLoan.name);
      expect(find.text(SampleLoan.balance), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Exchange the bundled image between two TLS sessions on this device',
    (tester) async {
      app.main();
      await _waitFor(tester, 'Start here');
      if (find.text('Add sample loan').evaluate().isNotEmpty) {
        await _tap(tester, 'Add sample loan');
      }
      await _waitFor(tester, SampleLoan.name);
      final controller = tester
          .widget<KutumbaApp>(find.byType(KutumbaApp))
          .controller;
      final address = InternetAddress.loopbackIPv4;
      final probe = await ServerSocket.bind(address, 0);
      final port = probe.port;
      await probe.close();
      final host = NearbySession.loopback(port);
      final receiver = NearbySession.loopback(port);
      final ready = Completer<String>();
      final codes = <String>[];
      final saved = <Inventory>[];
      void compare(String code) {
        codes.add(code);
        if (codes.length == 2) {
          expect(codes.first, codes.last);
          expect(saved, isEmpty);
          host.confirm();
          receiver.confirm();
        }
      }

      try {
        final result = await Future.wait([
          host.exchange(
            joinAddress: null,
            local: Inventory.sample(controller.statement!),
            listening: ready.complete,
            compare: compare,
            persist: (inventory) async => saved.add(inventory),
          ),
          ready.future.then(
            (ip) => receiver.exchange(
              joinAddress: ip,
              local: const Inventory.empty(),
              listening: (_) => fail('Unexpected listener'),
              compare: compare,
              persist: (inventory) async => saved.add(inventory),
            ),
          ),
        ], eagerError: true).timeout(const Duration(seconds: 45));
        expect(saved, hasLength(2));
        for (final inventory in result) {
          expect(SampleLoan.validImage(inventory.statement!), isTrue);
          expect(inventory.pending, isFalse);
          expect(inventory.lastSync, isNotNull);
        }
      } finally {
        host.close();
        receiver.close();
      }
    },
  );
  testWidgets('Protect a manual deposit and reject modified local data', (
    tester,
  ) async {
    app.main();
    await _waitFor(tester, 'Start here');
    final folder = await Directory.systemTemp.createTemp('fictional-deposit');
    try {
      final record = FamilyRecord(
        id: newRecordId(),
        kind: RecordKind.deposit,
        values: {
          'name': 'Practice reserve',
          'owner': 'Asha',
          'location': 'Blue box',
          'institution': 'Orchard Demo',
        },
      );
      final store = TrialStore(() async => folder, app.DeviceProtection());
      await store.save(const Inventory.empty().put(record));
      final data = await folder.list().single as File;
      final bytes = await data.readAsBytes();
      expect(latin1.decode(bytes).contains('Practice reserve'), isFalse);
      final reopened = await TrialStore(
        () async => folder,
        app.DeviceProtection(),
      ).read();
      expect(reopened.records.single.revision, record.revision);
      expect(reopened.pending, isTrue);
      bytes[bytes.length - 1] ^= 1;
      await data.writeAsBytes(bytes, flush: true);
      await expectLater(store.read(), throwsA(isA<PlatformException>()));
    } finally {
      await folder.delete(recursive: true);
    }
  });
  testWidgets(
    'Reopen an encrypted handoff and restore into separate device storage',
    (tester) async {
      app.main();
      await _waitFor(tester, 'Start here');
      final data = await rootBundle.load(SampleLoan.assetPath);
      final item = Inventory.sample(Uint8List.sublistView(data));
      final synthetic = newPaperCode();
      var file = await createBackup(item, synthetic);
      final directory = await Directory.systemTemp.createTemp(
        'kutumba-clean-restore',
      );
      File? handoff;
      try {
        if (Platform.isIOS) {
          final files = BackupFiles();
          final name = await files.write(file);
          handoff = (await files.choices()).singleWhere(
            (e) => e.uri.pathSegments.last == name,
          );
          file = (await files.read(handoff))!;
        }
        final copy = await openBackup(file, synthetic);
        final destination = TrialStore(
          () async => directory,
          app.DeviceProtection(),
        );
        await destination.restoreNew(copy.inventory);
        final restored = await destination.read();
        expect(restored.receipt, item.receipt);
        expect(restored.pending, isTrue);
        expect(restored.lastSync, isNull);
        await expectLater(
          destination.restoreNew(copy.inventory),
          throwsStateError,
        );
      } finally {
        await handoff?.delete();
        await directory.delete(recursive: true);
      }
    },
  );
  testWidgets(
    'Read new English loan and fund images through the native offline reader',
    (tester) async {
      app.main();
      await _waitFor(tester, 'Start here');
      for (final (name, kind, value) in [
        ('Home loan', RecordKind.loan, '1842600'),
        ('Mutual fund', RecordKind.investment, '359620'),
        if (Platform.isAndroid) ...[
          ('Fixed deposit', RecordKind.deposit, '250000'),
          ('Credit card', RecordKind.card, '45000'),
          ('Investment account', RecordKind.investment, '205600'),
        ],
      ]) {
        final jpg = cropPicture(practiceImage(name), const Area.all(), []);
        final fields = (await readLocalStatement(
          jpg,
          active: () => true,
        )).draft;
        expect(fields.kind, kind, reason: name);
        expect(fields['amount'], value, reason: name);
        if (kind == RecordKind.card) expect(fields['paymentAmount'], '12800');
        if (kind == RecordKind.loan) expect(fields['paymentAmount'], '26400');
      }
      if (Platform.isAndroid) {
        final input = cropPicture(printedRupee(), const Area.all(), []);
        final result = await readLocalStatement(input, active: () => true);
        expect(result.draft.kind, RecordKind.loan);
        expect(result.draft['amount'], '1459150', reason: 'Dark rupee loan');
        expect(result.draft.notes.join(' '), contains('second reading'));
        if (const bool.fromEnvironment('KUTUMBA_TEST_PICKER')) {
          const channel = MethodChannel('kutumba/trial');
          for (final source in [null, 'screenshots']) {
            final bytes = await channel
                .invokeMethod<Uint8List>('chooseScreenshot', source)
                .timeout(const Duration(seconds: 75));
            expect(bytes, isNotNull);
            expect(
              imageDigest(bytes!),
              imageDigest(practiceImage('Single fund details')),
            );
            final edited = cropPicture(bytes, const Area.all(), []);
            final fund = await readLocalStatement(edited, active: () => true);
            expect(fund.draft.kind, RecordKind.investment);
            expect(
              fund.draft['amount'],
              '148600',
              reason: 'Selected fund current amount',
            );
            expect(fund.draft['paymentAmount'], isEmpty);
          }
        }
      }
    },
  );
}
