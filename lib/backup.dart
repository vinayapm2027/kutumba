import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';

import 'inventory.dart';

/// Binary format v1. All record and receipt metadata lives inside the sealed
/// payload. The clear prefix, independent salt and nonce are authenticated.
const _magic = 'KUTUMBA1';
const _context = 'Kutumba offline backup v1';
const _headerSize = 8 + 32 + 12;
const _tagSize = 16;
const maxBackupBytes = maxInventoryBytes + 1024;

Uint8List _random(int n) {
  final rng = Random.secure();
  return Uint8List.fromList(List.generate(n, (_) => rng.nextInt(256)));
}

String _hex(List<int> data) =>
    data.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
String _check(List<int> data) =>
    _hex(hashes.sha256.convert(data).bytes.sublist(0, 4));

/// Eight groups of key material plus a transcription check. This is never a
/// password, device unlock PIN or cloud credential.
String newPaperCode() {
  final bytes = _random(32);
  final hex = _hex(bytes);
  final code = [
    for (int i = 0; i < 64; i += 8) hex.substring(i, i + 8),
    _check(bytes),
  ].join(' ');
  bytes.fillRange(0, bytes.length, 0);
  return code;
}

String cleanCode(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
Uint8List _decode(String input) {
  final hex = cleanCode(input);
  if (!RegExp(r'^[A-F0-9]{72}$').hasMatch(hex)) throw const BadCode();
  final bytes = Uint8List.fromList([
    for (int i = 0; i < 64; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
  if (_check(bytes) != hex.substring(64)) {
    bytes.fillRange(0, bytes.length, 0);
    throw const BadCode();
  }
  return bytes;
}

final class BadCode implements Exception {
  const BadCode();
}

final class UnsupportedBackup implements Exception {
  const UnsupportedBackup();
}

Future<SecretKey> _fileKey(String code, List<int> salt) async {
  final bytes = _decode(code);
  final root = SecretKey(bytes);
  try {
    return await Hkdf(
      hmac: Hmac.sha256(),
      outputLength: 32,
    ).deriveKey(secretKey: root, nonce: salt, info: utf8.encode(_context));
  } finally {
    root.destroy();
    bytes.fillRange(0, bytes.length, 0);
  }
}

final class Snapshot {
  const Snapshot._(
    this.inventory,
    this.created,
    this.lastSync,
    this.wasPending,
    this.card,
  );
  final String card;
  final Inventory inventory;
  final DateTime created;
  final DateTime? lastSync;
  final bool wasPending;
  int get archived => inventory.records.where((r) => r.archived).length;
  int get conflicts {
    final counts = <String, int>{};
    for (final r in inventory.records) {
      counts[r.id] = (counts[r.id] ?? 0) + 1;
    }
    return counts.values.where((count) => count > 1).length;
  }
}

Future<Uint8List> createBackup(Inventory inventory, String code) async {
  if (inventory.isEmpty) throw StateError('No records.');
  final salt = _random(32);
  final nonce = _random(12);
  final header = [...ascii.encode(_magic), ...salt, ...nonce];
  final key = await _fileKey(code, salt);
  final bytes = utf8.encode(
    jsonEncode({
      'created': DateTime.now().toUtc().toIso8601String(),
      'lastSync': inventory.lastSync?.toUtc().toIso8601String(),
      'pending': inventory.pending,
      'inventory': inventory.payload,
    }),
  );
  try {
    if (bytes.length + _headerSize + _tagSize > maxBackupBytes) {
      throw const FormatException();
    }
    final box = await AesGcm.with256bits().encrypt(
      bytes,
      secretKey: key,
      nonce: nonce,
      aad: header,
    );
    return Uint8List.fromList([...header, ...box.cipherText, ...box.mac.bytes]);
  } finally {
    key.destroy();
    bytes.fillRange(0, bytes.length, 0);
  }
}

DateTime _timestamp(Object? value) {
  if (value is! String) throw const FormatException();
  final date = DateTime.parse(value);
  if (!date.isUtc || date.toIso8601String() != value) {
    throw const FormatException();
  }
  return date;
}

Future<Snapshot> openBackup(Uint8List file, String code) async {
  if (file.length < (_headerSize + _tagSize + 1) ||
      file.length > maxBackupBytes) {
    throw const FormatException();
  }
  if (String.fromCharCodes(file, 0, 8) != _magic) {
    throw const UnsupportedBackup();
  }
  final key = await _fileKey(code, file.sublist(8, 40));
  final box = SecretBox(
    file.sublist(_headerSize, file.length - _tagSize),
    nonce: file.sublist(40, _headerSize),
    mac: Mac(file.sublist(file.length - _tagSize)),
  );
  try {
    final bytes = await AesGcm.with256bits().decrypt(
      box,
      secretKey: key,
      aad: file.sublist(0, _headerSize),
    );
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map<String, dynamic> ||
        data.length != 4 ||
        data['pending'] is! bool ||
        !data.containsKey('lastSync')) {
      throw const FormatException();
    }
    final inventory = Inventory.fromPayload(data['inventory']);
    final pending = data['pending'] as bool;
    if (inventory.isEmpty || (!pending && data['lastSync'] == null)) {
      throw const FormatException();
    }
    // Receipts from another phone are informational only.
    return Snapshot._(
      inventory,
      _timestamp(data['created']),
      data['lastSync'] == null ? null : _timestamp(data['lastSync']),
      pending,
      cleanCode(code).substring(64),
    );
  } on SecretBoxAuthenticationError {
    throw const FormatException('Unreadable backup.');
  } finally {
    key.destroy();
  }
}
