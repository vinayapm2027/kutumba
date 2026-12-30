import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'inventory.dart';
import 'nearby.dart';
import 'sample.dart';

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
    if (stage != TrialStage.home || hasLoan) return;
    _show(TrialStage.loading);
    try {
      await _write;
      if (!hasLoan) {
        final data = await rootBundle.load(SampleLoan.assetPath);
        await _save(Inventory.sample(Uint8List.sublistView(data)));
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
    if (_session != null || storageFailure || stage == TrialStage.loading) {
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
        EmptyExchange() => 'Both phones are empty. Add the sample loan on one phone and sync again.',
        NoWifi() => 'Join the same private Wi-Fi network on both phones. Internet access is unnecessary.',
        InvalidPeer() => 'Check the host address and the Wi-Fi network. Use the address shown on the other phone.',
        TimeoutException() =>
          'The connection timed out. Keep both apps open and start a new sync.',
        FileSystemException() =>
          'The record could not be saved. Check available space and retry.',
        FormatException() => 'The sample or statement failed verification. No unverified data was saved.',
        _ => 'Could not finish sync. Check local network access, use the same Wi-Fi and keep both apps open. Then retry.',
      };
      _show(TrialStage.failure);
    } finally {
      if (_session == session) _session = null;
    }
  }
}
