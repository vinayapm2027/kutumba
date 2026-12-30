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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = TrialController(TrialStore(_storage));
  runApp(KutumbaApp(controller: controller));
  unawaited(controller.load());
}
