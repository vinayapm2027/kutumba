import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'record.dart';
import 'sample.dart';

import 'package:crypto/crypto.dart';

const maxInventoryBytes = 8000000;

final class Inventory {
  const Inventory.empty()
    : statement = null,
      lastSync = null,
      pending = false,
      records = const [];
  Inventory.sample(Uint8List bytes, {DateTime? lastSync, bool pending = true})
    : this._(bytes.asUnmodifiableView(), const [], lastSync, pending);
  Inventory._(this.statement, this.records, this.lastSync, this.pending) {
    if (statement != null && !SampleLoan.validImage(statement!)) {
      throw const FormatException('Unexpected statement.');
    }
    if (records.length > 200 ||
        records.any((r) => r.id == FamilyRecord.example.id)) {
      throw const FormatException('Unexpected records.');
    }
  }

  final Uint8List? statement;
  final DateTime? lastSync;
  final bool pending;
  final List<FamilyRecord> records;
  bool get hasLoan => statement != null;
  bool get isEmpty => !hasLoan && records.isEmpty;
  List<FamilyRecord> get all => [if (hasLoan) FamilyRecord.example, ...records];
  Map<String, Object> get payload => {
    'schema': records.any((r) => r.filing != null) ? 3 : 2,
    'records': [for (final r in records) r.json],
    if (hasLoan) ...{
      'record': SampleLoan.record,
      'statement': base64Encode(statement!),
    },
  };
  String get receipt =>
      'stored/${sha256.convert(utf8.encode(jsonEncode(payload)))}';

  factory Inventory.fromPayload(Object? value) {
    if (value is! Map<String, dynamic> ||
        !const [2, 3].contains(value['schema']) ||
        value['records'] is! List) {
      throw const FormatException('Wrong inventory format.');
    }
    final items = value['records'] as List;
    if (items.length > 200) throw const FormatException();
    final records = items.map(FamilyRecord.decode).toList();
    if ((value['schema'] == 3) != records.any((r) => r.filing != null)) {
      throw const FormatException();
    }
    final rows = _merge(records);
    if (rows.length != items.length) {
      throw const FormatException('Invalid revisions.');
    }
    Uint8List? bytes;
    if (value.length != 2) {
      if (value.length != 4 ||
          !SampleLoan.validRecord(value['record']) ||
          value['statement'] is! String) {
        throw const FormatException('Unexpected sample.');
      }
      bytes = base64Decode(value['statement'] as String).asUnmodifiableView();
    }
    return Inventory._(bytes, rows, null, bytes != null || rows.isNotEmpty);
  }

  static List<FamilyRecord> _merge(Iterable<FamilyRecord> items) {
    final byRevision = {for (final item in items) item.revision: item};
    final seen = <String>{};
    for (final item in byRevision.values) {
      for (final parent in item.ancestors) {
        final previous = byRevision[parent];
        if (previous != null &&
            (previous.id != item.id ||
                parent == item.revision ||
                !item.ancestors.toSet().containsAll(previous.ancestors))) {
          throw const FormatException('Bad lineage.');
        }
        seen.add(parent);
      }
    }
    final active =
        byRevision.values.where((r) => !seen.contains(r.revision)).toList()
          ..sort((a, b) => a.revision.compareTo(b.revision));
    return List.unmodifiable(active);
  }

  Inventory combine(Inventory other) {
    final bytes = statement ?? other.statement;
    final merged = _merge([...records, ...other.records]);
    if (bytes == null && merged.isEmpty) throw const EmptyExchange();
    return Inventory._(bytes, merged, lastSync, true);
  }

  Inventory put(FamilyRecord record) {
    final items = records.where((r) => r.id == record.id);
    final existing = {for (final row in items) ...?row.filing?.sources};
    final added = (record.filing?.sources.toSet() ?? <String>{})
      ..removeAll(existing);
    if (added.isNotEmpty &&
        records.any((r) => r.filing?.sources.any(added.contains) ?? false)) {
      throw const FormatException('This image has already been filed.');
    }
    if (items.isEmpty
        ? record.ancestors.isNotEmpty
        : items.any((r) => !record.ancestors.contains(r.revision))) {
      throw StateError('Review all current versions before saving.');
    }
    return Inventory._(statement, _merge([...records, record]), lastSync, true);
  }

  Inventory acknowledged(DateTime time) =>
      Inventory._(statement, records, time.toUtc(), false);
}

final class EmptyExchange implements Exception {
  const EmptyExchange();
}

abstract interface class FileProtection {
  Future<Uint8List> seal(Uint8List bytes);
  Future<Uint8List> open(Uint8List bytes);
}

/// A verification is local evidence about a file the person identified as A
/// or B. No secret, removable-media identity or file path is retained.
final class BackupCheck {
  const BackupCheck(this.receipt, this.checked, this.created, this.card);
  final String receipt;
  final DateTime checked;
  final DateTime created;
  final String card;
  Map<String, Object> get json => {
    'receipt': receipt,
    'checked': checked.toUtc().toIso8601String(),
    'created': created.toUtc().toIso8601String(),
    'card': card,
  };
  factory BackupCheck.parse(Map<String, dynamic> json) {
    final card = json['card'] as String;
    if (!RegExp(r'^[A-F0-9]{8}$').hasMatch(card)) throw const FormatException();
    return BackupCheck(
      json['receipt'] as String,
      DateTime.parse(json['checked'] as String),
      DateTime.parse(json['created'] as String),
      card,
    );
  }
}

/// File replacement always stages ciphertext, including the local receipt.
/// Old plaintext files can only contain the exact public Phase 1 fixture.
class TrialStore {
  TrialStore(this._directory, this._protection);
  final Future<Directory> Function() _directory;
  final FileProtection _protection;
  static const _name = 'kutumba-inventory-v2.bin';

  Future<File> _checks() async =>
      File.fromUri((await _directory()).uri.resolve('kutumba-checks-v1.bin'));

  Future<Map<String, BackupCheck>> readChecks() async {
    // Losing a status marker must never block access to the vault.
    try {
      final file = await _checks();
      if (!await file.exists() || await file.length() > 4096) return {};
      final data = jsonDecode(
        utf8.decode(await _protection.open(await file.readAsBytes())),
      ) as Map<String, dynamic>;
      if (data.keys.any((k) => k != 'A' && k != 'B')) return {};
      return data.map(
        (k, v) => MapEntry(k, BackupCheck.parse(v as Map<String, dynamic>)),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> saveChecks(Map<String, BackupCheck> checks) async {
    final file = await _checks();
    final tmp = File('${file.path}.tmp');
    final bytes = utf8.encode(
      jsonEncode(checks.map((k, v) => MapEntry(k, v.json))),
    );
    await tmp.writeAsBytes(await _protection.seal(bytes), flush: true);
    await tmp.rename(file.path);
  }

  Future<Inventory> read() async {
    final dir = await _directory();
    final file = File.fromUri(dir.uri.resolve(_name));
    final legacy = !await file.exists();
    final source = legacy
        ? File.fromUri(dir.uri.resolve('kutumba-trial-v1.json'))
        : file;
    if (!await source.exists()) return const Inventory.empty();
    if (await source.length() > (legacy ? 120000 : maxInventoryBytes + 1024)) {
      throw const FormatException('File size.');
    }
    final raw = await source.readAsBytes();
    final data = jsonDecode(
      utf8.decode(legacy ? raw : await _protection.open(raw)),
    );
    if (data is! Map<String, dynamic> ||
        data.length != 3 ||
        data['pending'] is! bool ||
        !data.containsKey('lastSync')) {
      throw const FormatException('Invalid state.');
    }
    final payload = data['inventory'];
    if (legacy) {
      if (payload is! Map<String, dynamic> ||
          payload['schema'] != 1 ||
          payload.length != 3 ||
          !payload.containsKey('record') ||
          !payload.containsKey('statement')) {
        throw const FormatException();
      }
      payload['schema'] = 2;
      payload['records'] = [];
    }
    final inventory = Inventory.fromPayload(payload);
    final stamp = data['lastSync'];
    final time = stamp is String ? DateTime.tryParse(stamp) : null;
    if (inventory.isEmpty ||
        (time == null && (stamp != null || data['pending'] == false))) {
      throw const FormatException('Invalid receipt.');
    }
    return Inventory._(
      inventory.statement,
      inventory.records,
      time,
      data['pending'] as bool,
    );
  }

  /// Restore a separately verified candidate only to unused storage.
  /// No existing file (including an unreadable or legacy one) can be replaced.
  Future<Inventory> restoreNew(Inventory snapshot) async {
    if (snapshot.isEmpty) throw const FormatException();
    final dir = await _directory();
    final file = File.fromUri(dir.uri.resolve(_name));
    final legacy = File.fromUri(dir.uri.resolve('kutumba-trial-v1.json'));
    if (await file.exists() || await legacy.exists()) {
      throw StateError('Requires empty storage.');
    }
    final staged = await dir.createTemp('recovery-');
    try {
      final candidate = TrialStore(() async => staged, _protection);
      final clean = Inventory.fromPayload(snapshot.payload);
      await candidate.save(clean);
      final check = await candidate.read();
      if (check.receipt != clean.receipt ||
          !check.pending ||
          check.lastSync != null) {
        throw const FormatException();
      }
      if (await file.exists() || await legacy.exists()) {
        throw StateError('Storage changed.');
      }
      await File.fromUri(staged.uri.resolve(_name)).rename(file.path);
      return check;
    } finally {
      try {
        await staged.delete(recursive: true);
      } on FileSystemException {
        /* Only sealed temporary files can remain. */
      }
    }
  }

  Future<void> save(Inventory inventory) async {
    if (inventory.isEmpty) throw StateError('Cannot erase inventory.');
    final file = File.fromUri((await _directory()).uri.resolve(_name));
    final temp = File('${file.path}.tmp');
    final bytes = utf8.encode(
      jsonEncode({
        'inventory': inventory.payload,
        'pending': inventory.pending,
        'lastSync': inventory.lastSync?.toUtc().toIso8601String(),
      }),
    );
    if (bytes.length > maxInventoryBytes) {
      throw const FormatException('Trial limit.');
    }
    final sealed = await _protection.seal(bytes);
    await temp.writeAsBytes(sealed, flush: true);
    await temp.rename(file.path);
  }
}
