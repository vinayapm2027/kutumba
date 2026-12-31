import 'dart:convert';
import 'dart:io';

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
