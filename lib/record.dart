import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'sample.dart';
import 'document.dart';

enum RecordKind {
  cash('Cash & savings'),
  deposit('Deposit'),
  investment('Investment'),
  property('Property'),
  otherAsset('Other asset'),
  loan('Loan', debt: true),
  card('Credit card', debt: true),
  otherDebt('Other liability', debt: true);

  const RecordKind(this.label, {this.debt = false});
  final String label;
  final bool debt;
}

const currencies = {'INR': '₹', 'USD': 'US\$', 'EUR': '€', 'GBP': '£'};
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Civil dates never shift with a device's time zone.
DateTime? parseDay(String input) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(input);
  if (match == null) return null;
  final parts = [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
  final day = DateTime.utc(parts[0], parts[1], parts[2]);
  if (parts.first < 1900 ||
      day.year != parts[0] ||
      day.month != parts[1] ||
      day.day != parts[2]) {
    return null;
  }
  return day;
}

String dayLabel(String iso) {
  final d = parseDay(iso);
  return d == null ? 'Unknown' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// Store exact decimal text. Blank means unknown, never zero.
String? decimalAmount(String input) {
  final s = input.trim();
  if (s.isEmpty) return '';
  if (!RegExp(
    r'^(?:\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.\d{1,2})?$',
  ).hasMatch(s)) {
    return null;
  }
  final parts = s.replaceAll(',', '').split('.');
  if (parts.first.length > 14) return null;
  final whole = int.parse(parts.first).toString();
  final cents = parts.length == 2 ? parts.last.padRight(2, '0') : '00';
  return cents == '00' ? whole : '$whole.$cents';
}

String money(String amount, String currency) {
  if (amount.isEmpty) return 'Unknown';
  final parts = amount.split('.');
  final groups = <String>[];
  for (int end = parts.first.length; end > 0;) {
    final start = max(0, end - (groups.isEmpty || currency != 'INR' ? 3 : 2));
    groups.add(parts.first.substring(start, end));
    end = start;
  }
  return currencies[currency]! +
      groups.reversed.join(',') +
      (parts.length == 2 ? '.${parts.last}' : '');
}

String newRecordId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

const requiredFields = {'name', 'owner', 'location'};
const amountFields = {'amount', 'paymentAmount'};
const dateFields = {'asOf', 'due'};
const recordFields = <String, String>{
  'name': 'Record name',
  'owner': 'Owner',
  'location': 'Original documents',
  'institution': 'Institution',
  'reference': 'Last four digits',
  'amount': 'Balance or value',
  'asOf': 'As of',
  'paymentAmount': 'Next payment amount',
  'due': 'Due date',
  'payment': 'How it is paid',
  'handler': 'Who handles it',
  'contact': 'Who can help',
  'notes': 'Notes',
};
int fieldLimit(String key) => switch (key) {
  'notes' => 400,
  'reference' => 4,
  'due' || 'asOf' => 10,
  'amount' || 'paymentAmount' => 24,
  _ => 100,
};

String? fieldProblem(String key, String input) {
  final value = input.trim();
  if (value.isEmpty) {
    return requiredFields.contains(key)
        ? 'Enter ${recordFields[key]!.toLowerCase()}'
        : null;
  }
  if (value.length > fieldLimit(key)) {
    return 'Use ${fieldLimit(key)} characters or fewer';
  }
  if (RegExp(r'[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]')
      .hasMatch(value)) {
    return 'Use one line of plain text';
  }
  if (key == 'reference' && !RegExp(r'^\d{4}$').hasMatch(value)) {
    return 'Enter exactly four digits';
  }
  if (amountFields.contains(key) && decimalAmount(value) == null) {
    return 'Use up to 14 digits and two decimal places';
  }
  if (dateFields.contains(key) && parseDay(value) == null) {
    return 'Use a valid date in YYYY-MM-DD format';
  }
  if (!amountFields.contains(key) &&
      RegExp(r'(?:[0-9][ -]?){12}').hasMatch(value)) {
    return 'Use only the last four digits of a reference';
  }
  return null;
}

final _identifier = RegExp(r'^[0-9a-f]{32}$');
final _digest = RegExp(r'^[0-9a-f]{64}$');

/// Each edit remembers its predecessors. Offline siblings stay visible until
/// someone chooses a copy. Timestamps never determine which version wins.
final class FamilyRecord {
  FamilyRecord({
    required this.id,
    required this.kind,
    required Map<String, String> values,
    this.currency = 'INR',
    this.archived = false,
    this.filing,
    Iterable<String> parents = const [],
  }) : fields = Map.unmodifiable({
         for (final k in recordFields.keys)
           if (values.containsKey(k) && values[k]!.isNotEmpty) k: values[k]!,
       }),
       ancestors = List.unmodifiable(parents.toSet().toList()..sort()) {
    if (!_identifier.hasMatch(id) ||
        !currencies.containsKey(currency) ||
        ancestors.length > 256 ||
        ancestors.any((a) => !_digest.hasMatch(a)) ||
        values.keys.any((k) => !recordFields.containsKey(k)) ||
        (!kind.debt &&
            [
              'paymentAmount',
              'due',
              'payment',
            ].any((key) => this[key].isNotEmpty))) {
      throw const FormatException('Invalid record.');
    }
    for (final key in recordFields.keys) {
      final value = this[key];
      if (fieldProblem(key, value) != null ||
          value.trim() != value ||
          (amountFields.contains(key) && decimalAmount(value) != value)) {
        throw const FormatException('Invalid field.');
      }
    }
  }

  final Filing? filing;
  final String id;
  final RecordKind kind;
  final Map<String, String> fields;
  final String currency;
  final bool archived;
  final List<String> ancestors;
  String operator [](String key) => fields[key] ?? '';
  String get name => this['name'];
  String get reference =>
      this['reference'].isEmpty ? '' : '•• ${this['reference']}';
  String get subtitle => [
    this['institution'],
    this['owner'],
    reference,
  ].where((s) => s.isNotEmpty).join(' · ');
  Map<String, Object> get json => {
    'id': id,
    'kind': kind.name,
    'currency': currency,
    'archived': archived,
    'fields': fields,
    'ancestors': ancestors,
    if (filing != null) 'filing': filing!.json,
  };
  late final String revision = sha256
      .convert(utf8.encode(jsonEncode(json)))
      .toString();

  bool matches(String query) {
    final terms = [
      name,
      kind.label,
      kind.name,
      kind.debt ? 'liability' : 'asset',
      this['owner'],
      this['institution'],
      this['reference'],
      this['location'],
    ].join(' ').toLowerCase();
    return query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .every(terms.contains);
  }

  FamilyRecord revise({
    Map<String, String>? values,
    RecordKind? type,
    String? unit,
    bool? archive,
    Filing? imported,
    Iterable<FamilyRecord> also = const [],
  }) => FamilyRecord(
    id: id,
    kind: type ?? kind,
    values: values ?? fields,
    currency: unit ?? currency,
    archived: archive ?? archived,
    filing:
        imported ??
        (also.any((r) => r.filing != null)
            ? Filing({
                ...?filing?.sources,
                for (final r in also) ...?r.filing?.sources,
              }, image: filing?.jpeg)
            : filing),
    parents: [
      ...ancestors,
      revision,
      for (final other in also) ...[...other.ancestors, other.revision],
    ],
  );

  factory FamilyRecord.decode(Object? data) {
    if (data is! Map<String, dynamic> ||
        data.length != (data.containsKey('filing') ? 7 : 6) ||
        data['id'] is! String ||
        data['archived'] is! bool ||
        data['currency'] is! String ||
        data['fields'] is! Map<String, dynamic> ||
        data['ancestors'] is! List) {
      throw const FormatException();
    }
    final fields = data['fields'] as Map<String, dynamic>;
    final parents = data['ancestors'] as List;
    final kinds = RecordKind.values.where((k) => k.name == data['kind']);
    if (kinds.isEmpty ||
        fields.values.any((v) => v is! String || v.isEmpty) ||
        parents.length > 256 ||
        parents.any((p) => p is! String) ||
        parents.toSet().length != parents.length) {
      throw const FormatException();
    }
    return FamilyRecord(
      id: data['id'] as String,
      filing: data.containsKey('filing') ? Filing.decode(data['filing']) : null,
      kind: kinds.single,
      values: fields.cast<String, String>(),
      currency: data['currency'] as String,
      archived: data['archived'] as bool,
      parents: parents.cast<String>(),
    );
  }

  static final example = FamilyRecord(
    id: '00000000000000000000000000000000',
    kind: RecordKind.loan,
    values: {
      'name': SampleLoan.name,
      'owner': 'Joint',
      'location': SampleLoan.location,
      'institution': SampleLoan.bank,
      'reference': '6408',
      'amount': '1842600',
      'asOf': '2027-01-29',
      'paymentAmount': '26400',
      'due': '2027-02-05',
      'payment': SampleLoan.payment,
      'handler': 'Both partners',
      'contact': SampleLoan.contact,
    },
  );
}

/// Two partners can attach the same source to different existing records
/// while offline. Preserve both and flag the link until one is archived.
Set<String> sharedSourceIds(Iterable<FamilyRecord> rows) {
  final owners = <String, String>{};
  final result = <String>{};
  for (final row in rows) {
    if (row.archived) continue;
    for (final source in row.filing?.sources ?? const <String>[]) {
      final first = owners.putIfAbsent(source, () => row.id);
      if (first != row.id) result.addAll([first, row.id]);
    }
  }
  return result;
}

int emergencyOrder(FamilyRecord a, FamilyRecord b) {
  int rank(FamilyRecord r) => !r.kind.debt
      ? 2
      : r['due'].isEmpty
      ? 1
      : 0;
  final priority = rank(a).compareTo(rank(b));
  if (priority != 0) return priority;
  final date = a['due'].compareTo(b['due']);
  return date != 0
      ? date
      : a.name.toLowerCase().compareTo(b.name.toLowerCase());
}
