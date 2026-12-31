import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'filing.dart';
import 'rupees.dart';

Future<({String text, int confidence})> _read(Uint8List jpeg) async {
  const channel = MethodChannel('kutumba/trial');
  try {
    final response = await channel.invokeMapMethod<String, dynamic>(
      'readScreenshot',
      jpeg,
    );
    return (
      text: response?['text'] as String? ?? '',
      confidence: response?['confidence'] as int? ?? 0,
    );
  } on PlatformException {
    // A failed reader still permits manual entry.
  } on MissingPluginException {
    // Unsupported development platforms have no native OCR.
  }
  return (text: '', confidence: 0);
}

/// Read only already edited pixels. Additional strips never enter storage.
/// A weak, ambiguous, or inconsistent second reading leaves manual review.
Future<({FilingDraft draft, bool hasText})> readLocalStatement(
  Uint8List edited, {
  required bool Function() active,
}) async {
  final first = await _read(edited);
  final initial = suggestFields(first.text, confidence: first.confidence);
  final missing =
      initial['amount'].isEmpty ||
      (initial.kind?.debt == true && initial['paymentAmount'].isEmpty);
  final values = <String>[];
  if (active() && first.confidence >= 80 && initial.kind != null && missing) {
    try {
      final strips = await compute(rupeeStrips, edited);
      for (final pixels in strips) {
        if (!active()) break;
        final second = await _read(pixels);
        if (second.confidence >= 85) {
          values.add(second.text.trim());
        }
      }
    } on Exception {
      values.clear();
    }
  }
  return (
    draft: values.isEmpty
        ? initial
        : suggestFields(
            first.text,
            confidence: first.confidence,
            visualAmounts: values,
          ),
    hasText: first.text.trim().isNotEmpty,
  );
}
