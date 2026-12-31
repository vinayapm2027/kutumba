import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart'
    show CryptoUtils, X509Utils, Pkcs12Utils, ECPrivateKey, ECPublicKey;
import 'package:crypto/crypto.dart';

import 'inventory.dart';
import 'sample.dart';

/// Narrow trial policy: only an IPv4 Wi-Fi interface on a private /24.
/// Never resolve names, bind a wildcard address, or fall back to cellular.
bool isPrivateAddress(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return false;
  final b = address.rawAddress;
  return b[3] != 0 &&
      b[3] != 255 &&
      (b[0] == 10 ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168));
}

bool sameNetwork(InternetAddress local, InternetAddress remote) {
  final a = local.rawAddress;
  final b = remote.rawAddress;
  return isPrivateAddress(local) &&
      isPrivateAddress(remote) &&
      a[0] == b[0] &&
      a[1] == b[1] &&
      a[2] == b[2] &&
      a[3] != b[3];
}

Future<InternetAddress> wifiAddress() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  for (final net in interfaces) {
    final name = net.name.toLowerCase();
    if (Platform.isAndroid && !RegExp(r'^(wlan|ap|swlan)\d+$').hasMatch(name)) {
      continue;
    }
    if (Platform.isIOS && name != 'en0' && name != 'bridge100') continue;
    for (final address in net.addresses) {
      if (isPrivateAddress(address)) return address;
    }
  }
  throw const NoWifi();
}

final class NoWifi implements Exception {
  const NoWifi();
}

final class InvalidPeer implements Exception {
  const InvalidPeer();
}

const _maxFrame = 120000;
const _trialName = 'Kutumba Trial';
const _hello = 'kutumba-trial-1/confirmed';

String _displayCode(List<int> der) {
  final hex = sha256.convert(der).toString().toUpperCase();
  return [for (var i = 0; i < 16; i += 4) hex.substring(i, i + 4)].join(' ');
}

/// In-memory key and self-signed certificate for ONE connection. Never reuse
/// the key after disconnect, cancellation, or a failed pairing attempt.
({String certificate, String key, String code}) _identity() {
  final pair = CryptoUtils.generateEcKeyPair();
  final key = pair.privateKey as ECPrivateKey;
  final csr = X509Utils.generateEccCsrPem(
    {'CN': _trialName},
    key,
    pair.publicKey as ECPublicKey,
  );
  final pem = X509Utils.generateSelfSignedCertificate(key, csr, 1);
  final der = base64Decode(
    const LineSplitter()
        .convert(pem)
        .where((line) => !line.startsWith('---'))
        .join(),
  );
  return (
    certificate: pem,
    key: CryptoUtils.encodeEcPrivateKeyToPem(key),
    code: _displayCode(der),
  );
}

Future<({SecurityContext context, String code})> _hostIdentity({
  required bool usePkcs12,
}) async {
  final id = await Isolate.run(_identity);
  final context = SecurityContext()
    ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;
  if (usePkcs12) {
    // Use the same PKCS#12 for both calls. Loading just the private key can
    // succeed but leave the iOS TLS server without a certificate to present.
    final random = Random.secure();
    final password = base64UrlEncode(
      List.generate(24, (_) => random.nextInt(256)),
    );
    final p12 = Pkcs12Utils.generatePkcs12(
      id.key,
      [id.certificate],
      password: password,
      certPbe: 'PBE-SHA1-3DES',
    );
    context.useCertificateChainBytes(p12, password: password);
    context.usePrivateKeyBytes(p12, password: password);
  } else {
    context.useCertificateChainBytes(utf8.encode(id.certificate));
    context.usePrivateKeyBytes(utf8.encode(id.key));
  }
  return (context: context, code: id.code);
}

/// Reading is bounded even for a peer which never terminates a frame.
Stream<String> _frames(Stream<Uint8List> stream) async* {
  final frame = BytesBuilder(copy: true);
  await for (final bytes in stream) {
    var start = 0;
    for (var i = 0; i <= bytes.length; i++) {
      if (i < bytes.length && bytes[i] != 10) continue;
      if (frame.length + i - start > _maxFrame) throw const FormatException();
      frame.add(Uint8List.sublistView(bytes, start, i));
      start = i + 1;
      if (i < bytes.length) yield utf8.decode(frame.takeBytes());
    }
  }
}

/// Single-use foreground session. Both users must compare the displayed
/// certificate fingerprint in person. The server accepts exactly one socket.
class NearbySession {
  NearbySession() : _port = 47382, _test = false, _usePkcs12 = Platform.isIOS;

  // This path can only use loopback and exists for real socket tests.
  NearbySession.loopback(int port, {bool usePkcs12 = false})
    : _port = port,
      _test = true,
      _usePkcs12 = Platform.isIOS || usePkcs12;

  final int _port;
  final bool _test;
  final bool _usePkcs12;
  bool _closed = false;
  bool _host = false;
  bool _started = false;
  ServerSocket? _server;
  Future<void>? _serverClosed;
  Socket? _raw;
  SecureSocket? _tls;
  StreamIterator<String>? _reader;
  final _approval = Completer<void>();
  final _accept = Completer<Socket?>();

  void _checkOpen() {
    if (_closed) throw const SocketException('Cancelled.');
  }

  void confirm() {
    if (_tls != null && !_closed && !_approval.isCompleted) {
      _approval.complete();
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _serverClosed ??= _server?.close();
    if (!_accept.isCompleted) _accept.complete(null);
    if (!_approval.isCompleted) _approval.complete();
    unawaited(_reader?.cancel());
    _tls?.destroy();
    _raw?.destroy();
  }

  Future<String> _listen(
    InternetAddress local,
    void Function(String) ready,
  ) async {
    final id = await _hostIdentity(usePkcs12: _usePkcs12);
    _checkOpen();
    final server = await ServerSocket.bind(local, _port);
    if (_closed) {
      await server.close();
      _checkOpen();
    }
    _server = server;
    server.listen(
      (socket) {
        if (_closed ||
            _accept.isCompleted ||
            !(_test
                ? socket.remoteAddress.isLoopback
                : sameNetwork(local, socket.remoteAddress))) {
          socket.destroy();
          return;
        }
        _raw = socket;
        _accept.complete(socket);
        _serverClosed ??= server.close();
      },
      onError: (Object error) {
        if (!_accept.isCompleted) _accept.completeError(error);
      },
    );
    ready(local.address);
    final socket = await _accept.future.timeout(const Duration(minutes: 2));
    _checkOpen();
    if (socket == null) throw const SocketException('Cancelled.');
    _tls = await SecureSocket.secureServer(
      socket,
      id.context,
    ).timeout(const Duration(seconds: 12));
    return id.code;
  }

  Future<String> _connect(InternetAddress local, String address) async {
    final peer = InternetAddress.tryParse(address.trim());
    if (peer == null ||
        peer.address != address.trim() ||
        !(_test
            ? peer == InternetAddress.loopbackIPv4
            : sameNetwork(local, peer))) {
      throw const InvalidPeer();
    }
    final socket = await Socket.connect(
      peer,
      _port,
      sourceAddress: local,
      timeout: const Duration(seconds: 12),
    );
    if (_closed) {
      socket.destroy();
      _checkOpen();
    }
    _raw = socket;
    // No internet CA or implicit trust. This is a provisional TLS channel
    // until both people independently confirm the fingerprint below.
    final context = SecurityContext()
      ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;
    _tls = await SecureSocket.secure(
      socket,
      host: peer.address,
      context: context,
      onBadCertificate: (cert) => cert.subject.contains(_trialName),
    ).timeout(const Duration(seconds: 12));
    final cert = _tls!.peerCertificate;
    if (cert == null || !cert.subject.contains(_trialName)) {
      throw const InvalidPeer();
    }
    return _displayCode(cert.der);
  }

  Future<void> _write(String message) async {
    _checkOpen();
    _tls!.add(utf8.encode('$message\n'));
    await _tls!.flush().timeout(const Duration(seconds: 15));
  }

  Future<String> _read() async {
    _checkOpen();
    if (!await _reader!.moveNext().timeout(const Duration(seconds: 15))) {
      throw const SocketException('Peer disconnected.');
    }
    return _reader!.current;
  }

  Future<Inventory> exchange({
    required String? joinAddress,
    required Inventory local,
    required void Function(String) listening,
    required void Function(String) compare,
    required Future<void> Function(Inventory) persist,
  }) async {
    if (_started) throw StateError('Session was already used.');
    _started = true;
    _host = joinAddress == null;
    try {
      final ip = _test ? InternetAddress.loopbackIPv4 : await wifiAddress();
      _checkOpen();
      final code = joinAddress == null
          ? await _listen(ip, listening)
          : await _connect(ip, joinAddress);
      _checkOpen();
      _reader = StreamIterator(_frames(_tls!));
      compare(code);
      await _approval.future.timeout(const Duration(seconds: 90));
      _checkOpen();
      await _write(_hello);
      if (!await _reader!.moveNext().timeout(const Duration(seconds: 90)) ||
          _reader!.current != _hello) {
        throw const InvalidPeer();
      }
      // Alternating turns prevent both phones blocking on large writes.
      if (!_host) await _write(jsonEncode(local.payload));
      final other = Inventory.fromPayload(jsonDecode(await _read()));
      if (_host) await _write(jsonEncode(local.payload));
      final combined = local.combine(other);
      _checkOpen();
      await persist(combined);
      const receipt = 'stored/${SampleLoan.digest}';
      await _write(receipt);
      if (await _read() != receipt) throw const InvalidPeer();
      _checkOpen();
      return combined.acknowledged(DateTime.now());
    } finally {
      close();
      // A completed or cancelled exchange must release its port before retry.
      await _serverClosed;
    }
  }
}
