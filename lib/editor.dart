part of 'ui.dart';

class _Editor extends StatefulWidget {
  const _Editor(
    this.controller, {
    this.item,
    this.imported,
    this.prefill = const {},
    this.suggestedKind,
    this.reviewImage,
  });
  // Preview is deliberately separate from the optional retained attachment.
  final Uint8List? reviewImage;
  final Filing? imported;
  final Map<String, String> prefill;
  final RecordKind? suggestedKind;
  final TrialController controller;
  final FamilyRecord? item;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late RecordKind kind =
      widget.item?.kind ?? widget.suggestedKind ?? RecordKind.deposit;
  late String currency = widget.item?.currency ?? 'INR';
  late final fields = {
    for (final key in recordFields.keys)
      key: TextEditingController(
        text: widget.prefill[key] ?? widget.item?[key] ?? '',
      ),
  };
  final form = GlobalKey<FormState>();
  final typeAnchor = GlobalKey();
  final anchors = {
    for (final key in recordFields.keys)
      key: GlobalKey<FormFieldState<String>>(),
  };
  late bool needsKind =
      widget.imported != null &&
      widget.item == null &&
      widget.suggestedKind == null;
  bool saving = false;
  bool removeImage = false;
  int kindReset = 0;
  String? error;

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (saving) return;
    if (!form.currentState!.validate()) {
      if (needsKind) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (typeAnchor.currentContext != null) {
            Scrollable.ensureVisible(typeAnchor.currentContext!);
          }
        });
        return;
      }
      final first = anchors.values.firstWhere(
        (key) => key.currentState?.hasError == true,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (first.currentContext != null) {
          Scrollable.ensureVisible(first.currentContext!, alignment: .2);
        }
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final values = <String, String>{};
    for (final entry in fields.entries) {
      if (!kind.debt &&
          ['payment', 'paymentAmount', 'due'].contains(entry.key)) {
        continue;
      }
      final text = entry.value.text.trim();
      if (text.isNotEmpty) {
        values[entry.key] = amountFields.contains(entry.key)
            ? decimalAmount(text)!
            : text;
      }
    }
    if (widget.imported != null) {
      final item = widget.item;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            item == null ? 'File this record?' : 'Update ${item.name}?',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${kind.label} · $currency', style: _strong),
                for (final key in recordFields.keys)
                  if ((values[key] ?? '') != (item?[key] ?? '')) ...[
                    const SizedBox(height: 8),
                    Text(recordFields[key]!, style: _small),
                    if (item != null && item[key].isNotEmpty)
                      Text('Previously ${item[key]}'),
                    Text(values[key] ?? 'Removed', style: _strong),
                  ],
                _gap,
                Text(
                  widget.imported!.jpeg == null
                      ? 'No image will be saved.'
                      : widget.imported!.json['sha256'] ==
                            item?.filing?.json['sha256']
                      ? 'Keeping the prior image.'
                      : 'An image will be shared with this record.',
                ),
                const Text(
                  'Check the amounts and dates. Both partners can see this after sync.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm and save'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final item = widget.item;
      final data = item == null
          ? FamilyRecord(
              id:
                  widget.imported?.sources.first.substring(0, 32) ??
                  newRecordId(),
              filing: widget.imported,
              kind: kind,
              currency: currency,
              values: values,
            )
          : item.revise(
              type: kind,
              values: values,
              unit: currency,
              imported: removeImage
                  ? Filing(item.filing!.sources)
                  : widget.imported,
            );
      if (await widget.controller.saveRecord(data)) {
        if (mounted) Navigator.pop(context, true);
        return;
      }
    } on FormatException {
      /* Keep the draft open on invalid input or a trial limit. */
    }
    if (mounted) {
      setState(() {
        saving = false;
        error = 'Could not save. Check free space and trial limits. Your draft is still here.';
      });
    }
  }

  Future<void> _pickDay(String key) async {
    final day = await showDatePicker(
      context: context,
      initialDate: parseDay(fields[key]!.text) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(9999, 12, 31),
    );
    if (mounted && day != null) {
      fields[key]!.text = day.toIso8601String().substring(0, 10);
    }
  }

  Widget _input(String key, {String? hint}) {
    final amount = amountFields.contains(key);
    final date = dateFields.contains(key);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: TextFormField(
        key: anchors[key],
        controller: fields[key],
        enabled: !saving,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        keyboardType: amount
            ? const TextInputType.numberWithOptions(decimal: true)
            : key == 'reference'
            ? TextInputType.number
            : date
            ? TextInputType.datetime
            : TextInputType.text,
        textInputAction: TextInputAction.next,
        validator: (v) => fieldProblem(key, v ?? ''),
        decoration: InputDecoration(
          labelText: key == 'amount' && kind.debt
              ? 'Outstanding balance'
              : recordFields[key],
          hintText: date ? 'YYYY-MM-DD' : hint,
          prefixText: amount ? '$currency  ' : null,
          suffixIcon: date
              ? IconButton(
                  tooltip: 'Choose ${recordFields[key]!.toLowerCase()}',
                  onPressed: saving ? null : () => _pickDay(key),
                  icon: const Icon(Icons.calendar_today_outlined),
                )
              : null,
          border: const OutlineInputBorder(),
          errorMaxLines: 4,
        ),
      ),
    );
  }

  Widget _section(String label, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: _panel([Text(label, style: _strong), ...children]),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: _Page([
      _title(
        widget.imported != null
            ? 'Check your record'
            : widget.item == null
            ? 'Add record'
            : 'Edit record',
      ),
      if (widget.imported != null) ...[
        const Text(
          'Review every suggestion. Add the owner and where to find the original.',
          style: _strong,
        ),
        if (widget.reviewImage case final preview?)
          OutlinedButton.icon(
            icon: const Icon(Icons.image_outlined),
            onPressed: () => _showFilingImage(context, preview),
            label: const Text('Check the edited image'),
          ),
        _gap,
      ],
      if (widget.imported == null && widget.item?.filing?.jpeg != null)
        CheckboxListTile(
          value: removeImage,
          onChanged: saving ? null : (v) => setState(() => removeImage = v!),
          title: const Text('Remove attached image'),
          subtitle: const Text('Earlier backups still contain it.'),
        ),
      const Text(
        'Use fictional details only. Both partners will see all fields after sync, whoever owns the record.',
      ),
      const SizedBox(height: 6),
      const Text(
        'Leave out passwords, PINs and complete account or card numbers.',
        style: _small,
      ),
      Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _section('Essentials', [
              const SizedBox(height: 14),
              SizedBox(key: typeAnchor),
              DropdownButtonFormField<RecordKind>(
                key: ValueKey(kindReset),
                initialValue: needsKind ? null : kind,
                validator: (v) => v == null ? 'Choose a record type' : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Type',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final k in RecordKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Text(k.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: saving
                    ? null
                    : (next) async {
                        if (next == null) return;
                        if (kind.debt &&
                            !next.debt &&
                            [
                              'due',
                              'payment',
                              'paymentAmount',
                            ].any((k) => fields[k]!.text.isNotEmpty)) {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Change to an asset?'),
                              content: const Text(
                                'Saving as an asset removes the next payment details.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Change type'),
                                ),
                              ],
                            ),
                          );
                          if (!mounted) return;
                          if (ok != true) {
                            setState(() => kindReset++);
                            return;
                          }
                        }
                        setState(() {
                          kind = next;
                          needsKind = false;
                        });
                      },
              ),
              _input('name', hint: kind.debt ? 'Home loan' : 'Rainy day fund'),
              _input('owner', hint: 'Asha, Sam or Joint'),
              _input('location', hint: 'Blue folder, section 3'),
            ]),
            _section('Details · Optional', [
              _input('institution', hint: 'Grove Demo Bank'),
              _input('reference', hint: '1234'),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: currency,
                decoration: const InputDecoration(
                  labelText: 'Currency',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final unit in currencies.keys)
                    DropdownMenuItem(value: unit, child: Text(unit)),
                ],
                onChanged: saving ? null : (s) => setState(() => currency = s!),
              ),
              _input('amount'),
              _input('asOf'),
            ]),
            if (kind.debt)
              _section('Next payment · Optional', [
                _input('paymentAmount'),
                _input('due'),
                _input('payment', hint: 'Auto-debit from savings'),
              ]),
            _section('Who to ask · Optional', [
              _input('handler'),
              _input('contact', hint: 'Branch desk'),
              _input('notes', hint: 'Nominee or insurance details'),
            ]),
            _gap,
            const Text(
              'Blank details will stay unknown. Save on this phone, then use Sync now together.',
              style: _small,
            ),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            _gap,
            FilledButton(
              onPressed: saving ? null : _save,
              child: Text(saving ? 'Saving…' : 'Save record'),
            ),
          ],
        ),
      ),
    ]),
  );
}
