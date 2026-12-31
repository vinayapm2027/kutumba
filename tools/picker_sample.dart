import 'dart:io';

import 'package:kutumba/fictional.dart';

// Generated entirely from the same fictional data available in the trial.
void main() {
  final output = File('build/KutumbaFund.png');
  output.parent.createSync(recursive: true);
  output.writeAsBytesSync(practiceImage('Single fund details'));
}
