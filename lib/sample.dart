import 'package:crypto/crypto.dart';

/// The only fictional record and attachment accepted by the two-phone trial.
abstract final class SampleLoan {
  static const String name = 'Joint home loan';
  static const String bank = 'Grove Demo Bank';
  static const String reference = '•• 6408';
  static const String balance = '₹18,42,600';
  static const String asOf = '29 Jan 2027';
  static const String instalment = '₹26,400';
  static const String due = '5 Feb 2027';
  static const String payment = 'Auto-debit from joint savings •• 1052';
  static const String location = 'Home file · Blue folder · Section 3';
  static const String contact = 'Grove Demo Bank · Home loan desk';
  static const String assetPath = 'assets/sample-statement.png';
  static const String digest =
      '4f589dc8700c37cca8a882262847539a742c2c38cd7255b1206ab405c243fa9e';

  static const Map<String, String> record = {
    'name': name,
    'bank': bank,
    'reference': reference,
    'balance': balance,
    'asOf': asOf,
    'instalment': instalment,
    'due': due,
    'payment': payment,
    'location': location,
    'contact': contact,
  };

  static bool validImage(List<int> bytes) {
    if (bytes.length != 77567 || bytes.any((b) => b < 0 || b > 255)) {
      return false;
    }
    return sha256.convert(bytes).toString() == digest;
  }

  static bool validRecord(Object? value) {
    if (value is! Map<Object?, Object?> || value.length != record.length) {
      return false;
    }
    return record.entries.every((field) => field.value == value[field.key]);
  }
}
