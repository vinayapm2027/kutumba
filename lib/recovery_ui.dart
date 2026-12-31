part of 'ui.dart';

String _checkSummary(TrialController c) {
  if (c.checks.isEmpty) return 'No backup checked on this phone';
  final same = c.checks.values
      .where((e) => e.receipt == c.inventory.receipt)
      .toList();
  if (same.isEmpty) return 'Inventory changed since the last backup check';
  if (same.length == 2 && same.first.card != same.last.card) {
    return 'Drives checked with different cards';
  }
  return '${same.length} of 2 drive checks match this inventory';
}

String _when(BuildContext ctx, DateTime? value) {
  if (value == null) return 'No confirmed exchange';
  final local = value.toLocal();
  return '${MaterialLocalizations.of(ctx).formatShortDate(local)} · ${TimeOfDay.fromDateTime(local).format(ctx)}';
}

enum _Step { home, card, write, done, unlock, preview, restored }

class _RecoveryPage extends StatefulWidget {
  const _RecoveryPage(this.c, this.files);
  final TrialController c;
  final BackupFiles files;
  @override
  State<_RecoveryPage> createState() => _RecoveryState();
}

class _RecoveryState extends State<_RecoveryPage> with WidgetsBindingObserver {
  _Step step = _Step.home;
  bool busy = false;
  bool visible = false;
  String? error;
  String? notice;
  String? generated;
  String? expected;
  String? output;
  Snapshot? snapshot;
  Uint8List? selected;
  final input = TextEditingController();
  TrialController get c => widget.c;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    input.clear();
    input.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    input.clear();
    if (mounted) {
      setState(() {
        visible = false;
        if (step == _Step.card) {
          generated = null;
          expected = null;
          step = _Step.home;
          notice =
              'The card was dismissed. Make a new one if you did not finish.';
        }
      });
    }
  }

  void go(_Step next, {String? message}) {
    if (!mounted) return;
    setState(() {
      error = null;
      notice = message;
      input.clear();
      visible = false;
      step = next;
      if (next == _Step.home) {
        generated = null;
        expected = null;
        snapshot = null;
        selected = null;
        output = null;
      }
    });
  }

  Future<void> work(Future<void> Function() action) async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = switch (e) {
            BadCode() => 'Check all nine groups against your paper card.',
            UnsupportedBackup() =>
              'Unrecognised backup version. Use a compatible reader.',
            FormatException() => 'The file or code could not be verified. Try the matching card or another copy. Your inventory is unchanged.',
            PlatformException(code: 'local') =>
              'Select a USB drive or local device storage from the side menu.',
            _ => 'Could not complete this step. Check free space, the file and the drive, then retry.',
          };
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose() async {
    File? chosen;
    if (widget.files.usesFiles) {
      final options = await widget.files.choices();
      if (!mounted) return;
      if (options.isEmpty) {
        setState(
          () => error = 'Use Files to copy a .kutumba file from your USB drive into On My iPhone → Kutumba Filing → Backups. Then try again.',
        );
        return;
      }
      chosen = await showDialog<File>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Choose a copied backup'),
          children: [
            for (final file in options)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, file),
                child: Text(file.uri.pathSegments.last),
              ),
          ],
        ),
      );
      if (chosen == null || !mounted) return;
    }
    final file = await widget.files.read(chosen);
    if (file == null || !mounted) return;
    selected = file;
    go(_Step.unlock);
  }

  Future<void> export() async {
    if (expected != null && !cleanCode(input.text).endsWith(expected!)) {
      throw const BadCode();
    }
    final bytes = await createBackup(c.inventory, input.text);
    if (!mounted) return;
    input.clear();
    output = await widget.files.write(bytes);
    if (output != null) {
      go(_Step.done);
    } else {
      go(_Step.home, message: 'Save cancelled. No new copy has been verified.');
    }
  }

  Future<void> preview() async {
    snapshot = await openBackup(selected!, input.text);
    selected = null;
    go(_Step.preview);
  }

  Future<void> mark(String drive) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Checked drive $drive?'),
        content: Text(
          'Confirm this file came back from physical drive $drive. Kutumba can verify its contents but cannot identify your drives.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm drive'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    if (!await c.recordCheck(drive, snapshot!)) {
      throw const FileSystemException();
    }
    go(_Step.home, message: 'Drive $drive checked against this phone.');
  }

  Future<void> restore() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore on this phone?'),
        content: const Text(
          'A new encrypted local copy will be made. You can review it before starting a separate sync.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore now'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    if (!await c.restore(snapshot!)) throw const FileSystemException();
    go(_Step.restored);
  }

  Widget button(String label, VoidCallback action) =>
      FilledButton(onPressed: busy ? null : action, child: Text(label));

  Widget codeField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: input,
        enabled: !busy,
        obscureText: !visible,
        textCapitalization: TextCapitalization.characters,
        enableSuggestions: false,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        enableInteractiveSelection: false,
        autofillHints: null,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F -]')),
          LengthLimitingTextInputFormatter(90),
        ],
        decoration: InputDecoration(
          labelText: 'Paper code',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: visible ? 'Hide code' : 'Show code',
            onPressed: () => setState(() => visible = !visible),
            icon: Icon(
              visible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ),
      ),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: input,
        builder: (_, v, _) => Text(
          '${cleanCode(v.text).length} of 72 characters · Spaces optional',
          style: _small,
        ),
      ),
    ],
  );

  List<Widget> home() => [
    _title('Backup & recovery'),
    const Text(
      'Each drive needs a complete copy. Either partner can recover with one drive and the matching paper code.',
    ),
    _gap,
    _panel([
      Text(_checkSummary(c), style: _strong),
      for (final letter in ['A', 'B']) ...[
        const Divider(height: 24),
        if (c.checks[letter] case final check?) ...[
          Text(
            'Drive $letter · ${check.receipt == c.inventory.receipt ? 'Matches' : 'Out of date'}',
            style: _strong,
          ),
          Text('Created ${_when(context, check.created)}', style: _small),
          Text(
            'Checked ${_when(context, check.checked)} · Card ${check.card}',
            style: _small,
          ),
        ] else
          Text('Drive $letter · Unchecked', style: _small),
      ],
    ]),
    _gap,
    if (!c.inventory.isEmpty) ...[
      if (c.pending)
        const Text(
          'Changes are waiting to sync. A backup includes only the records on this phone.',
          style: TextStyle(color: _ochre),
        ),
      Text(_lastSync(context, c), style: _small),
      _gap,
      button('Back up with paper code', () {
        expected = null;
        go(_Step.write);
      }),
      TextButton(
        onPressed: busy
            ? null
            : () {
                generated = newPaperCode();
                go(_Step.card);
              },
        child: const Text('Make a new paper code'),
      ),
      const Text(
        'First time? Make one code and use it for both drives. A new code cannot open older files.',
        style: _small,
      ),
      _gap,
    ],
    _panel([
      const Text('Check or restore', style: _strong),
      const SizedBox(height: 6),
      Text(
        widget.files.usesFiles
            ? 'In Files, copy the encrypted file from the USB drive to On My iPhone → Kutumba Filing → Backups. Choose the copy you just brought back. On first use, tap below to create the folder.'
            : 'Connect a USB drive. Select the .kutumba file on the drive. Only a preview opens at first.',
        style: _small,
      ),
      _gap,
      FilledButton.tonalIcon(
        onPressed: busy ? null : () => work(choose),
        icon: const Icon(Icons.folder_open),
        label: const Text('Open a backup'),
      ),
    ], color: _mint),
    _gap,
    const Text('Lost one phone?', style: _strong),
    const Text(
      'Keep the other copy. Back it up, then sync only with the replacement in person. Compare every code group. A missing phone keeps its old data.',
      style: _small,
    ),
    _gap,
    const Text('Lost both phones?', style: _strong),
    const Text(
      'Start with one empty installation, a verified drive and its card. Check the date before restoring. There is no online reset.',
      style: _small,
    ),
  ];

  List<Widget> details() {
    final copy = snapshot!;
    final items = copy.inventory;
    final match = items.receipt == c.inventory.receipt;
    final active = items.all
        .where((r) => !r.archived)
        .map((r) => r.id)
        .toSet()
        .length;
    return [
      _title('Backup preview'),
      const Text('File verified · Nothing restored yet', style: _strong),
      _gap,
      _panel([
        _field('Backup created', _when(context, copy.created)),
        const Divider(height: 24),
        _field('Last sync on source', _when(context, copy.lastSync)),
        Text(
          copy.wasPending
              ? 'The source had pending changes.'
              : 'No pending changes were recorded.',
          style: _small,
        ),
        const Divider(height: 24),
        Text(
          '$active active · ${copy.archived} archived versions',
          style: _strong,
        ),
        Text(
          '${copy.conflicts} records to review · ${(items.hasLoan ? 1 : 0) + items.records.where((r) => r.filing?.jpeg != null).length} images',
          style: _small,
        ),
        Text('Paper card ${copy.card}', style: _small),
      ], color: _mint),
      _gap,
      const Text(
        'Check the contents and date against your other copies. A valid file may be old.',
        style: _small,
      ),
      _gap,
      if (c.inventory.isEmpty)
        button('Restore to empty phone', () => work(restore))
      else if (match) ...[
        const Text(
          'Matches the records on this phone. Mark only the drive you reopened.',
          style: _strong,
        ),
        _gap,
        for (final d in ['A', 'B']) ...[
          button('Confirm drive $d', () => work(() => mark(d))),
          const SizedBox(height: 8),
        ],
      ] else
        const Text(
          'The inventory differs. This phone already has records and cannot be overwritten. Restore on an empty installation instead.',
          style: TextStyle(color: _ochre),
        ),
      _gap,
      const Text('Included records', style: _strong),
      for (final item in items.all)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '${item.name} · ${item.archived ? 'Archived' : item.kind.label} · ${item['owner']}',
            style: _small,
          ),
        ),
    ];
  }

  List<Widget> content() {
    switch (step) {
      case _Step.home:
        return home();
      case _Step.card:
        return [
          _title('Your paper code'),
          const Text(
            'Fictional trial only. Write all nine groups in order, twice. Each person needs access to a sealed paper copy away from both drives.',
          ),
          _gap,
          _panel([
            for (final (i, group) in generated!.split(' ').indexed)
              Text(
                '${i + 1}   $group',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 20,
                  height: 1.55,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ], color: _mint),
          _gap,
          const Text(
            'Group 9 checks typing. Never photograph or message this code. Anyone with it and a backup can read everything. Kutumba does not keep a copy.',
            style: _small,
          ),
          _gap,
          button('Hide and confirm code', () {
            expected = generated!.split(' ').last;
            generated = null;
            go(_Step.write);
          }),
        ];
      case _Step.write:
      case _Step.unlock:
        final writing = step == _Step.write;
        return [
          _title(writing ? 'Create encrypted backup' : 'Open encrypted backup'),
          Text(
            writing
                ? 'Use the paper card you want to keep for both drives. Include all nine groups.'
                : 'Enter all nine groups from the paper card. Only a verified preview can be restored.',
          ),
          _gap,
          if (writing) ...[
            _panel([
              Text(
                '${c.records.length} saved versions, including archived items',
                style: _strong,
              ),
              Text(
                c.pending
                    ? 'Changes are waiting to sync.'
                    : 'Last exchange confirmed.',
                style: _small,
              ),
              const Text(
                'Use fictional data only. Select local storage. Avoid cloud folders and synced drives.',
                style: _small,
              ),
            ], color: _sand),
            _gap,
          ],
          codeField(),
          _gap,
          button(
            writing ? 'Save encrypted copy' : 'Verify and preview',
            () => work(writing ? export : preview),
          ),
        ];
      case _Step.done:
        return [
          _title('Check both drives'),
          Text(output!, style: _strong),
          _gap,
          Text(
            widget.files.usesFiles
                ? 'Open Files → On My iPhone → Kutumba Filing → Backups. Copy the new file to A, eject it, then copy it to B. Remove the local handoff copy after both copies are safely written.'
                : 'Keep this dated file. Use Files to copy it to a second USB drive, or save another with the same card. Keep earlier versions.',
          ),
          _gap,
          const Text(
            'Eject and reconnect each drive separately. Use Open a backup on a file brought back from that drive. Check the preview and confirm A or B. Saving alone does not verify a backup.',
          ),
          _gap,
          button('Return to backup checks', () => go(_Step.home)),
        ];
      case _Step.preview:
        return details();
      case _Step.restored:
        return [
          _title('Restored on this phone'),
          const Text(
            'Open Start here and check the documents before syncing with another phone. A previous device’s sync status was not copied.',
          ),
          _gap,
          button('Return to family records', () => Navigator.pop(context)),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: KeyedSubtree(
      key: ValueKey(step),
      child: _Page([
        if (notice != null) ...[
          Semantics(liveRegion: true, child: Text(notice!, style: _strong)),
          _gap,
        ],
        ...content(),
        if (busy && step != _Step.preview) ...[
          _gap,
          const LinearProgressIndicator(),
        ],
        if (error != null) ...[
          _gap,
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        if (step != _Step.home && step != _Step.done && step != _Step.restored)
          TextButton(
            onPressed: busy ? null : () => go(_Step.home),
            child: const Text('Cancel and clear'),
          ),
      ]),
    ),
  );
}
