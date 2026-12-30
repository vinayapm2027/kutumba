import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'sample.dart';

/// This trial deliberately has one immutable fixture and no user imports.
/// Receipt state is local and never supplied by a peer.
final class Inventory {
  const Inventory.empty() : statement = null, lastSync = null, pending = false;

  Inventory.sample(Uint8List bytes, {this.lastSync, this.pending = true})
    : statement = bytes.asUnmodifiableView() {
    if (!SampleLoan.validImage(bytes)) {
      throw const FormatException('Unexpected statement.');
    }
  }

  final Uint8List? statement;
  final DateTime? lastSync;
  final bool pending;
  bool get hasLoan => statement != null;

  Map<String, Object> get payload => {
    'schema': 1,
    if (hasLoan) ...{
      'record': SampleLoan.record,
      'statement': base64Encode(statement!),
    },
  };

  factory Inventory.fromPayload(Object? value) {
    if (value is! Map<String, dynamic> || value['schema'] != 1) {
      throw const FormatException('Wrong inventory format.');
    }
    if (value.length == 1) return const Inventory.empty();
    if (value.length != 3 ||
        !SampleLoan.validRecord(value['record']) ||
        value['statement'] is! String) {
      throw const FormatException('Unexpected record.');
    }
    return Inventory.sample(base64Decode(value['statement'] as String));
  }

  /// A union is sufficient for a single immutable sample. Never infer
  /// deletion from an empty peer, including during a retry after a failure.
  Inventory combine(Inventory other) {
    final bytes = statement ?? other.statement;
    if (bytes == null) throw const EmptyExchange();
    return Inventory.sample(bytes, lastSync: lastSync);
  }

  Inventory acknowledged(DateTime time) =>
      Inventory.sample(statement!, lastSync: time.toUtc(), pending: false);
}

final class EmptyExchange implements Exception {
  const EmptyExchange();
}

/// Private application storage for the public sample only. Files are replaced
/// atomically. Invalid or missing data is never silently "repaired" on load.
class TrialStore {
  TrialStore(this._directory);
  final Future<Directory> Function() _directory;

  Future<File> _file() async {
    final dir = await _directory();
    return File.fromUri(dir.uri.resolve('kutumba-trial-v1.json'));
  }

  Future<Inventory> read() async {
    final file = await _file();
    if (!await file.exists()) return const Inventory.empty();
    if (await file.length() > 120000) {
      throw const FormatException('Unexpected file size.');
    }
    final data = jsonDecode(await file.readAsString());
    if (data is! Map<String, dynamic> ||
        data.length != 3 ||
        data['pending'] is! bool ||
        !data.containsKey('lastSync')) {
      throw const FormatException('Invalid state.');
    }
    final inventory = Inventory.fromPayload(data['inventory']);
    final stamp = data['lastSync'];
    final time = stamp is String ? DateTime.tryParse(stamp) : null;
    if (!inventory.hasLoan ||
        (time == null && (stamp != null || data['pending'] == false))) {
      throw const FormatException('Invalid receipt.');
    }
    return Inventory.sample(
      inventory.statement!,
      lastSync: time,
      pending: data['pending'] as bool,
    );
  }

  Future<void> save(Inventory inventory) async {
    if (!inventory.hasLoan) throw StateError('Cannot erase the sample.');
    final file = await _file();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode({
        'inventory': inventory.payload,
        'pending': inventory.pending,
        'lastSync': inventory.lastSync?.toUtc().toIso8601String(),
      }),
      flush: true,
    );
    await temp.rename(file.path);
  }
}
