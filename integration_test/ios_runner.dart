import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_test/flutter_test.dart' show setUpAll;

import 'package:integration_test/integration_test.dart';

import 'continuity_test.dart' as suite;

// Simulator-only entry point. The host reads the report from this install's
// sandbox, so it never has to discover a VM service URI in a live log stream.
Future<void> main() async {
  // Dart's Platform.environment is empty on iOS. The host writes a fresh
  // launch ID into this simulator install's temporary directory instead.
  final directory = Directory.systemTemp;
  final run = File('${directory.path}/kutumba-run.txt').readAsStringSync();

  void report(Map<String, Object> fields) {
    final file = File('${directory.path}/kutumba-test.json');
    File('${file.path}.part')
      ..writeAsStringSync(jsonEncode({'run': run, ...fields}), flush: true)
      ..renameSync(file.path);
  }

  report({'phase': 'started'});
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // iOS Simulator enables its accessibility bridge in viewDidAppear. Wait
  // before testWidgets records its initial handle count. Keep the framework's
  // leak assertions and all accessibility checks enabled.
  setUpAll(() async {
    final timer = Stopwatch()..start();
    while (!PlatformDispatcher.instance.semanticsEnabled ||
        !binding.semanticsEnabled) {
      if (timer.elapsed > const Duration(seconds: 30)) {
        throw StateError(
          'The iOS simulator accessibility bridge did not start.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    report({'phase': 'ready'});
  });
  suite.main();
  final passed = await binding.allTestsPassed.future;
  report({
    'phase': 'finished',
    'passed': passed,
    'results': binding.results.map(
      (name, result) => MapEntry(name, result.toString()),
    ),
  });
}
