import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'inventory.dart';
import 'backup.dart';
import 'nearby.dart';
import 'sample.dart';
import 'record.dart';

enum TrialStage {
  loading,
  home,
  opening,
  hosting,
  joining,
  verifying,
  transferring,
  success,
  failure,
}

class TrialController extends ChangeNotifier {
  TrialController(this._store, {NearbySession Function()? createSession})
    : _createSession = createSession ?? NearbySession.new;

  final TrialStore _store;
  final NearbySession Function() _createSession;
  Inventory _local = const Inventory.empty();
  NearbySession? _session;
  Future<void> _write = Future.value();
  bool _disposed = false;
  TrialStage stage = TrialStage.loading;
  String address = '';
  String code = '';
  String error = '';
  bool storageFailure = false;
  bool isHost = false;
  Uint8List? get statement => _local.statement;
  bool get hasLoan => _local.hasLoan;
  List<FamilyRecord> get records => _local.all;
  bool _saving = false;
  Inventory get inventory => _local;
  Map<String, BackupCheck> _checks = {};
  Map<String, BackupCheck> get checks => Map.unmodifiable(_checks);
  bool get _canChange =>
      !_disposed &&
      !_saving &&
      _session == null &&
      stage == TrialStage.home &&
      !storageFailure;

  Future<bool> restore(Snapshot snapshot) async {
    if (!_canChange || !_local.isEmpty) return false;
    _saving = true;
    try {
      await _write;
      if (!_local.isEmpty) return false;
      _local = await _store.restoreNew(snapshot.inventory);
      if (!_disposed) notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
    }
  }

  Future<bool> recordCheck(String drive, Snapshot snapshot) async {
    if (!_canChange ||
        !['A', 'B'].contains(drive) ||
        snapshot.inventory.receipt != _local.receipt) {
      return false;
    }
    _saving = true;
    try {
      await _write;
      if (snapshot.inventory.receipt != _local.receipt) return false;
      final next = {
        ..._checks,
        drive: BackupCheck(
          _local.receipt,
          DateTime.now().toUtc(),
          snapshot.created,
          snapshot.card,
        ),
      };
      await _store.saveChecks(next);
      _checks = next;
      if (!_disposed) notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
    }
  }

  Future<bool> saveRecord(FamilyRecord record) async {
    if (_saving ||
        _session != null ||
        stage != TrialStage.home ||
        storageFailure) {
      return false;
    }
    _saving = true;
    try {
      await _write;
      await _save(_local.put(record));
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
    }
  }

  bool get pending => _local.pending;
  DateTime? get lastSync => _local.lastSync;

  void _show(TrialStage next) {
    if (_disposed) return;
    stage = next;
    notifyListeners();
  }

  void _storageError() {
    storageFailure = true;
    error = 'The trial record could not be read or saved. Check free space and reload. The saved copy has not been reset.';
    _show(TrialStage.failure);
  }

  @override
  void dispose() {
    _disposed = true;
    _session?.close();
    _session = null;
    super.dispose();
  }

  Future<void> load() async {
    if (_session != null) return;
    _show(TrialStage.loading);
    try {
      await _write;
      _local = await _store.read();
      _checks = await _store.readChecks();
      storageFailure = false;
      _show(TrialStage.home);
    } catch (_) {
      _storageError();
    }
  }

  Future<void> _save(Inventory value) {
    final operation = _write.then((_) async {
      await _store.save(value);
      _local = value;
      if (!_disposed) notifyListeners();
    });
    _write = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> addSample() async {
    if (_saving || stage != TrialStage.home || hasLoan) return;
    _show(TrialStage.loading);
    try {
      await _write;
      if (!hasLoan) {
        final data = await rootBundle.load(SampleLoan.assetPath);
        await _save(
          _local.combine(Inventory.sample(Uint8List.sublistView(data))),
        );
      }
      _show(TrialStage.home);
    } catch (_) {
      _storageError();
    }
  }

  Future<void> host() => _sync(null);
  Future<void> join(String input) => _sync(input);

  Future<void> confirm() async {
    if (stage != TrialStage.verifying) return;
    _session?.confirm();
    _show(TrialStage.transferring);
  }

  void cancel() {
    _session?.close();
    _session = null;
    address = code = error = '';
    _show(TrialStage.home);
  }

  Future<void> _sync(String? input) async {
    if (_saving ||
        _session != null ||
        storageFailure ||
        stage == TrialStage.loading) {
      return;
    }
    final session = _session = _createSession();
    isHost = input == null;
    error = code = address = '';
    _show(isHost ? TrialStage.opening : TrialStage.joining);
    try {
      await _write;
      if (_session != session) return;
      final complete = await session.exchange(
        joinAddress: input,
        local: _local,
        listening: (ip) {
          address = ip;
          _show(TrialStage.hosting);
        },
        compare: (fingerprint) {
          code = fingerprint;
          _show(TrialStage.verifying);
        },
        persist: _save,
      );
      if (_session != session) return;
      await _save(complete);
      if (_session == session) _show(TrialStage.success);
    } catch (problem) {
      if (_session != session) return;
      error = switch (problem) {
        EmptyExchange() =>
          'Both phones are empty. Add a record on one phone and sync again.',
        NoWifi() => 'Join the same private Wi-Fi network on both phones. Internet access is unnecessary.',
        InvalidPeer() => 'Check the host address and use the same trial version on both phones.',
        TimeoutException() =>
          'The connection timed out. Keep both apps open and start a new sync.',
        FileSystemException() =>
          'The record could not be saved. Check available space and retry.',
        FormatException() => 'Check the record format and trial size limit. The exchange could not be verified.',
        _ => 'Could not finish sync. Check local network access, use the same Wi-Fi and keep both apps open. Then retry.',
      };
      _show(TrialStage.failure);
    } finally {
      if (_session == session) _session = null;
    }
  }
}
