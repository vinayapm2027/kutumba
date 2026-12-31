import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'controller.dart';
import 'inventory.dart';
import 'ui.dart';

Future<Directory> _storage() async {
  const channel = MethodChannel('kutumba/trial');
  return Directory((await channel.invokeMethod<String>('directory'))!);
}

final class DeviceProtection implements FileProtection {
  static const _channel = MethodChannel('kutumba/trial');
  @override
  Future<Uint8List> seal(Uint8List bytes) async =>
      (await _channel.invokeMethod<Uint8List>('seal', bytes))!;
  @override
  Future<Uint8List> open(Uint8List bytes) async =>
      (await _channel.invokeMethod<Uint8List>('open', bytes))!;
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = TrialController(TrialStore(_storage, DeviceProtection()));
  runApp(KutumbaApp(controller: controller));
  unawaited(controller.load());
}
