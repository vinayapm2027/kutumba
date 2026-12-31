import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kutumba/record.dart';
import 'package:kutumba/document.dart';
import 'package:kutumba/fictional.dart';

import 'package:test/test.dart';
import 'package:kutumba/inventory.dart';
import 'package:kutumba/nearby.dart';
import 'package:kutumba/sample.dart';

// Platform encryption is exercised separately on the device.
class _FixtureCodec implements FileProtection {
  @override
  Future<Uint8List> seal(Uint8List bytes) async => bytes;
  @override
  Future<Uint8List> open(Uint8List bytes) async => bytes;
}

void main() {
  final fixture = Inventory.sample(
    File(SampleLoan.assetPath).readAsBytesSync(),
  );
  late Directory folder;
  late TrialStore hostStore;
  late TrialStore guestStore;
  late NearbySession host;
  late NearbySession guest;
  late int port;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('kutumba-trial-test');
    hostStore = TrialStore(
      () => Directory('${folder.path}/one').create(),
      _FixtureCodec(),
    );
    guestStore = TrialStore(
      () => Directory('${folder.path}/two').create(),
      _FixtureCodec(),
    );
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = probe.port;
    await probe.close();
    host = NearbySession.loopback(port);
    guest = NearbySession.loopback(port);
  });

  tearDown(() async {
    host.close();
    guest.close();
    await folder.delete(recursive: true);
  });

  Future<List<Inventory>> sync(
    Inventory one,
    Inventory two, {
    bool interrupt = false,
    bool diskFull = false,
  }) async {
    final ready = Completer<String>();
    final codes = <String>[];
    var saves = 0;
    void compare(String code) {
      codes.add(code);
      if (codes.length == 2) {
        expect(codes.first, matches(r'^[A-F0-9]{4}( [A-F0-9]{4}){3}$'));
        expect(codes.last, codes.first);
        expect(saves, 0);
        guest.confirm();
        if (interrupt) {
          host.close();
        } else {
          host.confirm();
        }
      }
    }

    final first = host.exchange(
      joinAddress: null,
      local: one,
      listening: ready.complete,
      compare: compare,
      persist: (item) async {
        saves++;
        if (diskFull) throw const FileSystemException('Simulated disk full');
        await hostStore.save(item);
      },
    );
    final second = ready.future.then(
      (address) => guest.exchange(
        joinAddress: address,
        local: two,
        listening: (_) => fail('Unexpected listener'),
        compare: compare,
        persist: (item) async {
          saves++;
          await guestStore.save(item);
        },
      ),
    );
    // Wait for both directory writers to stop before tearDown. A simulated
    // failure on one side can arrive while the peer is still flushing.
    final results = await Future.wait([first, second]);
    expect(saves, 2);
    await hostStore.save(results.first);
    await guestStore.save(results.last);
    return results;
  }

  for (final sender in ['host', 'guest', 'both']) {
    test('TLS exchange from $sender and cold reopen', () async {
      final result = await sync(
        sender == 'guest' ? const Inventory.empty() : fixture,
        sender == 'host' ? const Inventory.empty() : fixture,
      );
      for (final item in [
        ...result,
        await hostStore.read(),
        await guestStore.read(),
      ]) {
        expect(item.hasLoan, isTrue);
        expect(item.statement, orderedEquals(fixture.statement!));
        expect(item.lastSync, isNotNull);
        expect(item.pending, isFalse);
        expect(SampleLoan.validRecord(item.payload['record']), isTrue);
      }
    });
  }
  test(
    'the iOS PKCS#12 host presents the certificate used for pairing',
    () async {
      host = NearbySession.loopback(port, usePkcs12: true);
      final result = await sync(fixture, const Inventory.empty());
      expect(SampleLoan.validImage(result.last.statement!), isTrue);
    },
  );
  test('two empty devices cannot falsely report success', () async {
    await expectLater(
      sync(const Inventory.empty(), const Inventory.empty()),
      throwsA(isA<EmptyExchange>()),
    );
    expect((await guestStore.read()).hasLoan, isFalse);
  });
  test('abort before mutual approval leaves original data unchanged', () async {
    await hostStore.save(fixture);
    await expectLater(
      sync(fixture, const Inventory.empty(), interrupt: true),
      throwsA(isA<SocketException>()),
    );
    expect((await hostStore.read()).pending, isTrue);
    expect((await guestStore.read()).hasLoan, isFalse);
  });
  test('a failed write gives no completion receipt', () async {
    await expectLater(
      sync(fixture, const Inventory.empty(), diskFull: true),
      throwsA(isA<FileSystemException>()),
    );
    expect((await guestStore.read()).lastSync, isNull);
  });
  test(
    'retry after a rejected code and repeat sync do not duplicate the loan',
    () async {
      await guestStore.save(fixture);
      await expectLater(
        sync(const Inventory.empty(), fixture, interrupt: true),
        throwsA(isA<SocketException>()),
      );
      for (var attempt = 0; attempt < 2; attempt++) {
        host.close();
        guest.close();
        host = NearbySession.loopback(port);
        guest = NearbySession.loopback(port);
        await sync(await hostStore.read(), await guestStore.read());
        for (final store in [hostStore, guestStore]) {
          final reopened = await store.read();
          expect(reopened.payload, equals(fixture.payload));
          expect(reopened.pending, isFalse);
        }
      }
    },
  );
  test('a cancelled listener releases its port and cannot be reused', () async {
    final opened = Completer<void>();
    Future<Inventory> listen() => host.exchange(
      joinAddress: null,
      local: fixture,
      listening: (_) => opened.complete(),
      compare: (_) => fail('No peer was present'),
      persist: (_) async => fail('No transfer occurred'),
    );
    final stopped = expectLater(listen(), throwsA(isA<SocketException>()));
    await opened.future;
    host.close();
    await stopped;
    await expectLater(listen(), throwsStateError);
    final replacement = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      port,
    );
    await replacement.close();
  });
  test(
    'the network policy excludes hostnames, public addresses and other subnets',
    () {
      final local = InternetAddress('192.168.50.24');
      expect(sameNetwork(local, InternetAddress('192.168.50.180')), isTrue);
      for (final peer in [
        '192.168.1.2',
        '192.168.50.255',
        '192.168.50.0',
        '192.168.50.24',
        '172.32.0.1',
        '127.0.0.1',
        '8.8.8.8',
        '::1',
      ]) {
        expect(sameNetwork(local, InternetAddress(peer)), isFalse);
      }
      expect(InternetAddress.tryParse('example.com'), isNull);
    },
  );
  final deposit = FamilyRecord(
    id: newRecordId(),
    kind: RecordKind.deposit,
    values: {
      'name': 'Rainy day',
      'location': 'Green folder',
      'owner': 'Asha',
      'institution': 'Oak Demo',
      'amount': '25000.25',
    },
  );
  final credit = FamilyRecord(
    id: newRecordId(),
    kind: RecordKind.card,
    values: {
      'name': 'Everyday',
      'location': 'Box',
      'owner': 'Joint',
      'due': '2027-01-03',
      'paymentAmount': '250',
    },
  );
  test('two manual records cross TLS without the public fixture, reopen and acknowledge', () async {
    final out = await sync(
      const Inventory.empty().put(deposit),
      const Inventory.empty().put(credit),
    );
    for (final inv in [
      ...out,
      await hostStore.read(),
      await guestStore.read(),
    ]) {
      expect(inv.hasLoan, isFalse);
      expect(
        inv.records.map((e) => e.name),
        unorderedEquals(['Rainy day', 'Everyday']),
      );
      expect(inv.receipt, out.first.receipt);
      expect(inv.pending, isFalse);
      expect(inv.lastSync, isNotNull);
    }
  });
  test('retained screenshot crosses TLS and reopens on both sides', () async {
    final source = practiceImage('Fixed deposit');
    final jpg = cropPicture(source, const Area.all(), [
      const Area(.2, .2, .6, .4),
    ]);
    final imported = deposit.revise(
      imported: Filing([imageDigest(source)], image: jpg),
    );
    final original = const Inventory.empty().put(deposit);
    final result = await sync(original.put(imported), original);
    for (final inv in [
      ...result,
      await guestStore.read(),
      await hostStore.read(),
    ]) {
      expect(inv.records.single.revision, imported.revision);
      expect(imageDigest(inv.records.single.filing!.jpeg!), imageDigest(jpg));
      expect(inv.pending, isFalse);
    }
  });
  test('a rejected local save cannot mark a manual edit delivered', () async {
    final first = fixture.put(deposit);
    await hostStore.save(first);
    await expectLater(
      sync(first, const Inventory.empty().put(credit), diskFull: true),
      throwsA(isA<FileSystemException>()),
    );
    expect((await hostStore.read()).payload, first.payload);
    expect((await hostStore.read()).pending, isTrue);
  });
  test(
    'the public v1 sample migrates, and damaged v2 never falls back to it',
    () async {
      final one = await Directory('${folder.path}/one').create();
      final old = File('${one.path}/kutumba-trial-v1.json');
      final oldData = {...fixture.payload, 'schema': 1}..remove('records');
      await old.writeAsString(
        jsonEncode({'inventory': oldData, 'lastSync': null, 'pending': true}),
      );
      final migrated = await hostStore.read();
      expect(migrated.hasLoan, isTrue);
      await hostStore.save(migrated.put(deposit));
      expect((await hostStore.read()).records.single.name, deposit.name);
      await File('${one.path}/kutumba-inventory-v2.bin')
          .writeAsString('broken');
      await expectLater(hostStore.read(), throwsFormatException);
    },
  );
  test('a corrupt or unexpected record and attachment are rejected', () async {
    final bad = {
      ...fixture.payload,
      'statement': base64Encode([1, 2, 3]),
    };
    expect(() => Inventory.fromPayload(bad), throwsFormatException);
    expect(
      () => Inventory.fromPayload({...fixture.payload, 'extra': 'reject'}),
      throwsFormatException,
    );
    expect(() => Inventory.fromPayload({'schema': 2}), throwsFormatException);
    await hostStore.save(fixture);
    final file = Directory('${folder.path}/one').listSync().single as File;
    await file.writeAsString('broken');
    await expectLater(hostStore.read(), throwsFormatException);
    expect(await file.readAsString(), 'broken');
  });
}
