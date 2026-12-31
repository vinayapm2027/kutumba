part of 'ui.dart';

List<FamilyRecord> _copies(TrialController c, FamilyRecord item) =>
    c.records.where((r) => r.id == item.id).toList();
bool _hasConflicts(List<FamilyRecord> rows) =>
    rows.map((r) => r.id).toSet().length != rows.length;
List<FamilyRecord> _active(TrialController c) =>
    c.records.where((r) => !r.archived).toList()..sort(emergencyOrder);

class _Library extends StatefulWidget {
  const _Library(this.controller);
  final TrialController controller;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String get query => search.text;
  String filter = 'All';
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final records = c.records;
    final repeated = sharedSourceIds(records);
    final filters = [
      'All',
      'Assets',
      'Liabilities',
      if (records.any((r) => r.archived)) 'Archived',
      if (_hasConflicts(records) || repeated.isNotEmpty) 'Review',
    ];
    final visible = filters.contains(filter) ? filter : 'All';
    final matches =
        records
            .where(
              (r) =>
                  r.matches(query) &&
                  switch (visible) {
                    'Archived' => r.archived,
                    'Assets' => !r.archived && !r.kind.debt,
                    'Liabilities' => !r.archived && r.kind.debt,
                    'Review' =>
                      _copies(c, r).length > 1 || repeated.contains(r.id),
                    _ => !r.archived,
                  },
            )
            .toList()
          ..sort(emergencyOrder);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            const Text(
              'Family records',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                letterSpacing: -.4,
              ),
            ),
            FilledButton.icon(
              onPressed: () async {
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => _Editor(c)),
                );
                if (mounted && saved == true) {
                  setState(() {
                    search.clear();
                    filter = 'All';
                  });
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Add record'),
            ),
          ],
        ),
        _gap,
        OutlinedButton.icon(
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('File a screenshot'),
          onPressed: () async {
            final saved = await Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => _FilingPage(c)),
            );
            if (mounted && saved == true) {
              setState(() {
                search.clear();
                filter = 'All';
              });
            }
          },
        ),
        _gap,
        if (records.isNotEmpty) ...[
          TextField(
            key: const ValueKey('search'),
            controller: search,
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search records',
              hintText: 'Name, owner, bank or last four',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: _radius),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final choice in filters)
                ChoiceChip(
                  label: Text(choice),
                  selected: choice == visible,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => filter = choice),
                ),
            ],
          ),
          if (repeated.isNotEmpty) ...[
            _gap,
            _panel([
              const Text('Check for duplicate holdings', style: _strong),
              const Text(
                'One screenshot is linked to separate records. Choose Review and compare them before using either amount.',
              ),
            ], color: _sand),
          ],
          if (_hasConflicts(records)) ...[
            _gap,
            _panel([
              const Text('Edits to review', style: _strong),
              const Text(
                'Both versions are saved. Choose Review to compare them before relying on a payment.',
              ),
            ], color: _sand),
          ],
          if (matches.isEmpty) ...[
            _gap,
            const Text('No matching records in this view.', style: _small),
          ],
          if (visible == 'Review')
            for (final item in {for (final r in matches) r.id: r}.values)
              _row(context, c, item)
          else
            for (final debt in [true, false])
              if (matches.any((r) => r.kind.debt == debt)) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 2),
                  child: Text(debt ? 'Liabilities' : 'Assets', style: _strong),
                ),
                for (final item in matches.where((r) => r.kind.debt == debt))
                  _row(context, c, item),
              ],
        ] else
          _panel([
            const Text('No records on this phone yet.', style: _strong),
            const SizedBox(height: 6),
            const Text(
              'Add a fictional asset or liability, or try the sample loan and statement. Both partners can see every record after sync.',
              style: _small,
            ),
          ]),
        if (!c.hasLoan) ...[
          _gap,
          OutlinedButton.icon(
            onPressed: c.addSample,
            icon: const Icon(Icons.description_outlined),
            label: const Text('Add sample loan'),
          ),
        ],
      ],
    );
  }
}

Widget _row(BuildContext context, TrialController c, FamilyRecord item) {
  final conflict = _copies(c, item).length > 1;
  final debt = item.kind.debt;
  final icon = switch (item.kind) {
    RecordKind.cash => Icons.wallet_outlined,
    RecordKind.deposit => Icons.account_balance_outlined,
    RecordKind.investment => Icons.show_chart,
    RecordKind.property => Icons.home_outlined,
    RecordKind.loan => Icons.real_estate_agent_outlined,
    RecordKind.card => Icons.credit_card,
    _ => Icons.folder_outlined,
  };
  return Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Semantics(
      button: true,
      child: Material(
        color: Colors.white,
        borderRadius: _radius,
        child: InkWell(
          borderRadius: _radius,
          onTap: () => _open(context, (ctx) => _detail(ctx, c, item)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: debt ? _sand : _mint,
                  child: Icon(icon, color: debt ? _ochre : _jade),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: _strong),
                      Text(item.subtitle, style: _small),
                      if (conflict)
                        const Text(
                          'Review edits',
                          style: TextStyle(
                            color: _ochre,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      else if (item['due'].isNotEmpty)
                        Text('Due ${dayLabel(item['due'])}', style: _small)
                      else
                        Text(item.kind.label, style: _small),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: _dim),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _urgent(BuildContext context, TrialController c) {
  final active = _active(c);
  if (active.isEmpty) {
    return _Page([
      _title('Start here'),
      const Text(
        'No active records yet. Add a fictional record or sync with the other phone.',
      ),
      _gap,
      Text(_lastSync(context, c), style: _small),
    ]);
  }
  final first = active.first;
  return _Page([
    _title('Start here'),
    Text(
      first.kind.debt
          ? 'Earliest recorded payment'
          : 'Where to find your assets',
      style: _small,
    ),
    _gap,
    if (sharedSourceIds(active).contains(first.id)) ...[
      const Text(
        'Another record uses the same screenshot. Review both before acting.',
        style: _strong,
      ),
      _row(context, c, first),
    ] else if (_copies(c, first).length > 1) ...[
      const Text(
        'Two versions need review. Compare them before using these details.',
        style: _strong,
      ),
      _row(context, c, first),
    ] else ...[
      Text(first.name, style: _strong),
      Text(first.subtitle, style: _small),
      ..._information(context, c, first, urgent: true),
    ],
    if (active.length > 1) ...[
      const SizedBox(height: 24),
      const Text('Other family records', style: _strong),
      for (final item in active.skip(1)) _row(context, c, item),
    ],
    _gap,
    Text(_lastSync(context, c), style: _small),
    if (c.pending)
      const Text('Changes on this phone are waiting to sync.', style: _small),
  ]);
}

List<Widget> _information(
  BuildContext ctx,
  TrialController c,
  FamilyRecord r, {
  bool urgent = false,
}) {
  final image = c.statement;
  Widget detail(String name) =>
      _field(recordFields[name]!, r[name].isEmpty ? 'Unknown' : r[name]);
  final fields = <Widget>[
    detail('location'),
    detail('contact'),
    detail('handler'),
    if (!urgent) ...[
      _field(
        '${r.kind.debt ? 'Outstanding balance' : 'Balance or value'} · ${dayLabel(r['asOf'])}',
        money(r['amount'], r.currency),
      ),
      if (r['notes'].isNotEmpty) detail('notes'),
    ],
  ];
  return [
    if (r.kind.debt) ...[
      _gap,
      _panel([
        Text(
          'Due · ${dayLabel(r['due'])}',
          style: const TextStyle(color: _ochre, fontWeight: FontWeight.w600),
        ),
        Text(
          money(r['paymentAmount'], r.currency),
          style: const TextStyle(
            fontSize: 25,
            color: _ochre,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          r['payment'].isEmpty ? 'Payment method unknown' : r['payment'],
          style: const TextStyle(color: _ochre),
        ),
        if (r['due'].isNotEmpty &&
            r['due'].compareTo(
                  DateTime.now().toIso8601String().substring(0, 10),
                ) <
                0)
          const Text(
            'This date has passed. Check whether it was paid.',
            style: _small,
          ),
      ], color: _sand),
    ],
    _gap,
    _panel([
      for (final f in fields) ...[
        if (f != fields.first) const Divider(height: 26),
        f,
      ],
    ]),
    if (r.filing?.jpeg case final photo?) ...[
      _gap,
      FilledButton.tonalIcon(
        icon: const Icon(Icons.image_outlined),
        label: const Text('View attached image'),
        onPressed: () => _open(
          ctx,
          (_) => _Page([
            _title(r.name),
            const Text('Saved screenshot · Pinch to zoom', style: _small),
            _gap,
            InteractiveViewer(
              maxScale: 6,
              child: Image.memory(
                photo,
                semanticLabel: 'Approved screenshot of ${r.name}',
              ),
            ),
          ]),
        ),
      ),
    ],
    if (r == FamilyRecord.example && image != null) ...[
      _gap,
      FilledButton.tonalIcon(
        icon: const Icon(Icons.description_outlined),
        label: const Text('View statement'),
        onPressed: () => _open(
          ctx,
          (_) => _Page([
            _title('Loan statement'),
            const Text('Sample image · Pinch to zoom', style: _small),
            _gap,
            InteractiveViewer(
              maxScale: 5,
              child: Image.memory(
                image,
                semanticLabel:
                    '${SampleLoan.name}, ${SampleLoan.bank}, ${SampleLoan.reference}. ${SampleLoan.balance} outstanding as of ${SampleLoan.asOf}. ${SampleLoan.instalment} due ${SampleLoan.due}.',
                errorBuilder: (_, _, _) =>
                    const Text('The statement could not be opened.'),
              ),
            ),
          ]),
        ),
      ),
    ],
  ];
}

Future<void> _change(
  BuildContext context,
  TrialController c,
  FamilyRecord item, {
  bool resolve = false,
}) async {
  final action = resolve
      ? 'Keep this version'
      : item.archived
      ? 'Restore record'
      : 'Archive record';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$action?'),
      content: Text(
        resolve
            ? 'This choice replaces the other versions on this phone and will be shared at the next sync.'
            : item.archived
            ? 'This will return the record to the active inventory.'
            : 'Archived records stay available under Archived and are shared at the next sync.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  var saved = false;
  try {
    saved = await c.saveRecord(
      item.revise(
        archive: resolve ? item.archived : !item.archived,
        also: _copies(c, item),
      ),
    );
  } on FormatException {
    saved = false;
  }
  if (!context.mounted) return;
  if (saved) {
    Navigator.pop(context);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not save this change. The original is still available.',
        ),
      ),
    );
  }
}

Widget _detail(BuildContext ctx, TrialController c, FamilyRecord item) {
  final versions = _copies(c, item);
  final conflict = versions.length > 1;
  return _Page([
    if (conflict) ...[
      _title('Review edits'),
      const Text(
        'Compare the saved copies. Choosing a version applies to the whole record.',
      ),
      _gap,
    ],
    if (sharedSourceIds(c.records).contains(item.id)) ...[
      const Text(
        'Possible duplicate · Check other records under Review. Archive a duplicate only if you are sure.',
        style: TextStyle(color: _ochre),
      ),
      _gap,
    ],
    for (final (index, r) in versions.indexed) ...[
      if (conflict) Text('Version ${index + 1}', style: _strong),
      _title(r.name),
      Text('${r.kind.label} · ${r.subtitle}', style: _small),
      if (r.archived) const Text('Archived', style: _strong),
      ..._information(ctx, c, r),
      _gap,
      if (conflict) ...[
        FilledButton(
          onPressed: () => _change(ctx, c, r, resolve: true),
          child: const Text('Keep this version'),
        ),
        const Divider(height: 40),
      ] else if (r != FamilyRecord.example) ...[
        if (!r.archived)
          FilledButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit record'),
            onPressed: () async {
              final saved = await Navigator.push<bool>(
                ctx,
                MaterialPageRoute(builder: (_) => _Editor(c, item: r)),
              );
              if (ctx.mounted && saved == true) Navigator.pop(ctx);
            },
          ),
        TextButton(
          onPressed: () => _change(ctx, c, r),
          child: Text(r.archived ? 'Restore record' : 'Archive record'),
        ),
      ],
    ],
    Text(_lastSync(ctx, c), style: _small),
  ]);
}
