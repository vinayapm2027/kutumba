import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test.dart';

import 'continuity_test.dart' as suite;

// Simulator-only entry point. The host reads the report from this install's
// sandbox, so it never has to discover a VM service URI in a live log stream.
Future<void> main() async {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final run = Platform.environment['KUTUMBA_TEST_RUN']!;
  final directory = Directory(
    '${Platform.environment['HOME']!}/Library/Caches',
  );
  directory.createSync(recursive: true);

  void report(Map<String, Object> fields) {
    final file = File('${directory.path}/kutumba-test.json');
    File('${file.path}.part')
      ..writeAsStringSync(jsonEncode({'run': run, ...fields}), flush: true)
      ..renameSync(file.path);
  }

  report({'phase': 'started'});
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
