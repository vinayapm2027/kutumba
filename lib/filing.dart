import 'record.dart';

/// Label-driven candidates, never a saved record. No totals or inferred owners.
final class Suggestion {
  const Suggestion(this.value, this.evidence);
  final String value, evidence;
}

final class FilingDraft {
  FilingDraft(this.kind, this.kindLine, this.suggestions, this.notes);
  final RecordKind? kind;
  final String? kindLine;
  final Map<String, Suggestion> suggestions;
  final List<String> notes;
  String operator [](String key) => suggestions[key]?.value ?? '';

  List<FamilyRecord> likely(Iterable<FamilyRecord> rows) {
    final reference = this['reference'];
    final institution = this['institution'].toLowerCase();
    return rows
        .where(
          (r) =>
              reference.isNotEmpty && r['reference'] == reference ||
              (institution.isNotEmpty &&
                  institution == r['institution'].toLowerCase() &&
                  r.kind == kind),
        )
        .toList();
  }
}

String? _readDay(String input) {
  final s = input.toLowerCase().trim();
  if (parseDay(s) != null) return s;
  final match = RegExp(r'^(\d{1,2})[ -]([a-z]{3,9})[ ,\-]+(\d{4})$')
      .firstMatch(s);
  if (match == null) return null;
  const months = [
    'january',
    'february',
    'march',
    'april',
    'may',
    'june',
    'july',
    'august',
    'september',
    'october',
    'november',
    'december',
  ];
  final token = match[2]!;
  final month =
      months.indexWhere((m) => m == token || m.substring(0, 3) == token) + 1;
  final iso =
      '${match[3]}-${month.toString().padLeft(2, '0')}-${match[1]!.padLeft(2, '0')}';
  return parseDay(iso) == null ? null : iso;
}

String _mask(String line) =>
    line.replaceAllMapped(RegExp(r'(?:\d[ -]?){8,}\d'), (m) {
      final digits = m[0]!.replaceAll(RegExp(r'\D'), '');
      return '•• ${digits.substring(digits.length - 4)}';
    });

final _categories = <RecordKind, RegExp>{
  RecordKind.card: RegExp(
    r'\bcredit card\b|\bcard statement\b',
    caseSensitive: false,
  ),
  RecordKind.loan: RegExp(
    r'\bloan\b|\bprincipal outstanding\b',
    caseSensitive: false,
  ),
  RecordKind.deposit: RegExp(
    r'\b(?:fixed deposit|term deposit|recurring deposit|FD|RD)\b',
    caseSensitive: false,
  ),
  RecordKind.investment: RegExp(
    r'\b(mutual funds?|investments?|portfolio|equity fund|index fund|demat|folio|stocks|etf)\b',
    caseSensitive: false,
  ),
  RecordKind.cash: RegExp(r'\bsavings account\b', caseSensitive: false),
};
final _money = RegExp(
  r'^(?:(?:₹|rs\.?|inr)\s*)?([0-9][0-9,]*(?:\.\d{1,2})?)(?:\s*INR)?$',
  caseSensitive: false,
);
const _amounts = <RecordKind, String>{
  RecordKind.card: r'total outstanding|outstanding balance|current outstanding|statement balance|outstanding amount|balance outstanding',
  RecordKind.loan: r'principal outstanding|outstanding principal|principal balance|loan outstanding|outstanding balance|outstanding amount',
  RecordKind.deposit: r'deposit amount|principal amount|principal|current balance|deposit value',
  RecordKind.cash: r'account balance|current balance|closing balance|balance',
  RecordKind.investment: r'current value|market value|current market value|portfolio value|total current value|present value',
};
const _payments = <RecordKind, String>{
  RecordKind.card: r'total amount due|total payment due|amount due|total due',
  RecordKind.loan: r'next instalment|next installment|next emi|emi amount|emi|instalment amount|installment amount|monthly emi|monthly instalment',
};
FilingDraft suggestFields(String text, {required int confidence}) {
  final lines = text
      .split(RegExp(r'[\n\r]+'))
      .map((l) => l.trim().replaceAll(RegExp(r'\s+'), ' '))
      .where((s) => s.isNotEmpty && s.length <= 180)
      .take(200)
      .toList();
  final hits = <RecordKind, String>{};
  final warnings = <String>{};
  final found = <String, Suggestion>{};
  final blocked = <String>{};
  void skip(String key) {
    blocked.add(key);
    found.remove(key);
    warnings.add('Check ${recordFields[key]!.toLowerCase()} manually.');
  }

  void add(String key, String? value, String line) {
    if (blocked.contains(key)) return;
    if (value == null ||
        value.isEmpty ||
        fieldProblem(key, value) != null ||
        (found.containsKey(key) && found[key]!.value != value)) {
      skip(key);
      return;
    }
    found[key] = Suggestion(value, _mask(line));
  }

  for (final line in lines) {
    if (RegExp(
      r'^(paid|autopay|auto.debit|payment method|pay from|repayment|linked|debit from)\b',
      caseSensitive: false,
    ).hasMatch(line)) {
      continue;
    }
    for (final category in _categories.entries) {
      if (category.value.hasMatch(line)) {
        hits.putIfAbsent(category.key, () => line);
      }
    }
  }
  final kind = hits.length == 1 ? hits.keys.first : null;
  if (kind == null) {
    warnings.add(
      'Choose the type yourself. The image does not identify a single holding.',
    );
  }
  final unclear = confidence < 72;
  final foreign = RegExp(
    r'[$€£]|\b(?:USD|EUR|GBP|CAD|AUD|JPY|AED)\b',
    caseSensitive: false,
  ).hasMatch(text);
  if (unclear) {
    warnings.add(
      'Text quality is uncertain. Enter the numbers and dates manually.',
    );
  }
  if (foreign) {
    warnings.add('Check the currency. Only INR amounts are suggested.');
  }
  String? after(String line, String pattern) {
    final re = RegExp(
      '^(?:$pattern)'
      r'(?:\s*[:=–—]\s*|\s+)(.+)$',
      caseSensitive: false,
    );
    final match = re.firstMatch(line);
    return match?[1]?.trim();
  }

  for (final line in lines) {
    final bank = after(
      line,
      r'bank name|bank|institution|fund house|amc|lender|broker|issuer',
    );
    if (bank != null) {
      add('institution', bank, line);
    } else if (RegExp(
      r"^[A-Za-z][A-Za-z &.'-]{1,70} (?:Bank|Bank Ltd\.?|Mutual Fund|AMC|Securities)$",
      caseSensitive: false,
    ).hasMatch(line)) {
      add('institution', line, line);
    }
    if (unclear) continue;
    if (RegExp(
      r'\b(?:ending|ends in|last (?:four|4)|account|loan|folio|card|deposit|a/c|fd)\b',
      caseSensitive: false,
    ).hasMatch(line)) {
      final suffix = RegExp(
        r'(?:[xX*•●]{2,}|ending(?: in)?|ends in|last (?:four|4)(?: digits)?)\s*[:\-]?\s*(\d{4})$',
        caseSensitive: false,
      ).firstMatch(line);
      if (suffix != null) add('reference', suffix[1], line);
    }
    final date = after(
      line,
      r'as of|as on|valuation date|statement date|balance as of|value as on',
    );
    if (date != null) add('asOf', _readDay(date), line);
    if (kind == null) continue;
    if (kind.debt) {
      final due = after(
        line,
        r'payment due date|due date|emi due date|next emi date|payment due on|next payment date|due on',
      );
      if (due != null) add('due', _readDay(due), line);
    }
    if (foreign) continue;
    for (final pair in {
      'amount': _amounts[kind],
      'paymentAmount': _payments[kind],
    }.entries) {
      if (pair.value == null) continue;
      final tail = after(line, pair.value!);
      if (tail == null) continue;
      if (pair.key == 'paymentAmount' &&
          RegExp(r'^(?:due|date)\b', caseSensitive: false).hasMatch(tail)) {
        continue;
      }
      final match = _money.firstMatch(tail);
      add(pair.key, match == null ? null : decimalAmount(match[1]!), line);
    }
  }
  if (kind != null && !found.containsKey('amount')) {
    warnings.add(
      'No clear balance or current value. Leave it blank if unknown.',
    );
  }
  if (kind == RecordKind.investment) {
    warnings.add(
      'Review one holding at a time. Invested cost, returns, units and NAV are excluded.',
    );
  }
  return FilingDraft(
    kind,
    kind == null ? null : _mask(hits[kind]!),
    Map.unmodifiable(found),
    List.unmodifiable(warnings),
  );
}
