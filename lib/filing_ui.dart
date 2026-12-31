part of 'ui.dart';

Uint8List _crop((Uint8List, Area, List<Area>) task) =>
    cropPicture(task.$1, task.$2, task.$3);

void _showFilingImage(BuildContext context, Uint8List edited) {
  _open(
    context,
    (_) => _Page([
      _title('Image preview'),
      InteractiveViewer(
        maxScale: 7,
        child: Image.memory(edited, semanticLabel: 'Edited screenshot'),
      ),
    ]),
  );
}

class _FilingPage extends StatefulWidget {
  const _FilingPage(this.c);
  final TrialController c;
  @override
  State<_FilingPage> createState() => _FilingState();
}

class _FilingState extends State<_FilingPage> {
  static const channel = MethodChannel('kutumba/trial');
  LocalPicture? picture;
  Uint8List? raw, jpeg;
  Area crop = const Area.all();
  final masks = <Area>[];
  final checked = <String>{};
  bool hiding = false, keep = false;
  String? progress, error;
  String example = examples.keys.first;
  FilingDraft? draft;
  String? duration;
  FamilyRecord? target;
  late final timer = Stopwatch();
  bool get busy => progress != null;
  TrialController get c => widget.c;
  List<FamilyRecord> get recorded => c.records
      .where((r) => r.filing?.sources.contains(picture?.source) ?? false)
      .toList();

  void evictDraft() {
    if (picture != null) MemoryImage(picture!.preview).evict();
    if (jpeg != null) MemoryImage(jpeg!).evict();
    raw = null;
    jpeg = null;
    picture = null;
    draft = null;
  }

  @override
  void dispose() {
    evictDraft();
    super.dispose();
  }

  void reset() {
    setState(() {
      evictDraft();
      masks.clear();
      checked.clear();
      crop = const Area.all();
      hiding = false;
      keep = false;
      target = null;
      error = null;
    });
  }

  Future<void> choose(bool demo, {bool screenshots = false}) async {
    if (busy) return;
    setState(() {
      progress = 'Opening image on this phone…';
      error = null;
    });
    try {
      final bytes = demo
          ? await compute(practiceImage, example)
          : await channel.invokeMethod<Uint8List>(
              'chooseScreenshot',
              screenshots ? 'screenshots' : null,
            );
      if (!mounted || bytes == null) return;
      final safe = await compute(preparePicture, bytes);
      if (!mounted) return;
      picture = safe;
      if (recorded.isEmpty) raw = bytes;
    } on PlatformException catch (e) {
      error = switch (e.code) {
        'permission' => 'Allow access to selected fictional photos in Settings, then try again.',
        'large' => 'This image exceeds 12 MB. Choose a smaller screenshot.',
        'local' =>
          Platform.isAndroid
              ? 'This source is unavailable offline. Tap Open Screenshots folder or browse device storage → DCIM → Screenshots.'
              : 'Select an allowed image stored on this phone.',
        'file' => 'The device could not read this file. Check that it opens on this phone in airplane mode.',
        _ => 'Cannot open this local image. Try another screenshot.',
      };
    } catch (_) {
      error = 'Choose a still PNG, JPEG or WebP up to 12 MB and 12 megapixels, with no side over 6,000 pixels. Trim long screenshots first.';
    } finally {
      if (mounted) setState(() => progress = null);
    }
  }

  Future<void> analyze() async {
    if (busy || raw == null) return;
    setState(() {
      progress = 'Preparing the visible pixels…';
      error = null;
    });
    try {
      final bytes = await compute(_crop, (raw!, crop, masks.toList()));
      if (!mounted) return;
      setState(() => progress = 'Reading English text on this phone…');
      timer
        ..reset()
        ..start();
      final result = await readLocalStatement(bytes, active: () => mounted);
      timer.stop();
      if (!mounted) return;
      final data = result.draft;
      duration =
          '${(timer.elapsedMilliseconds / 1000).toStringAsFixed(1)} s · On this phone';
      if (!result.hasText) error = 'No readable text. Try a clearer crop or enter the details yourself.';
      draft = data;
      jpeg = bytes;
      checked.clear();
      keep = false;
      target = null;
    } catch (_) {
      error = 'Could not prepare that section. Try a larger, clearer area.';
    } finally {
      if (mounted) setState(() => progress = null);
    }
  }

  Future<void> edit() async {
    final data = draft!;
    final existing = target;
    final ids = <String>{...?existing?.filing?.sources, picture!.source};
    if (ids.length > 64) {
      setState(
        () => error = 'This record reached the trial limit of 64 imports. Edit it manually.',
      );
      return;
    }
    if (recorded.isNotEmpty) return;
    if (existing == null && data.likely(c.records).isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Is this a different holding?'),
          content: const Text(
            'A similar record already exists. Choose it to update a balance without adding another holding.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Review matches'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Different holding'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    final suggested = <String, String>{for (final k in checked) k: data[k]};
    // Dates and balances must stay paired when updating an existing holding.
    if (existing != null) {
      for (final (amount, date) in [
        ('amount', 'asOf'),
        ('paymentAmount', 'due'),
      ]) {
        if (checked.contains(amount) != checked.contains(date)) {
          if (checked.contains(amount)) {
            suggested[date] = '';
          } else {
            suggested[amount] = '';
          }
        }
      }
    }
    final filing = Filing(ids, image: keep ? jpeg : existing?.filing?.jpeg);
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _Editor(
          c,
          item: existing,
          imported: filing,
          prefill: suggested,
          suggestedKind: data.kind,
          reviewImage: jpeg,
        ),
      ),
    );
    if (mounted && saved == true) Navigator.pop(context, true);
  }

  Widget action(String label, VoidCallback onTap) =>
      FilledButton(onPressed: busy ? null : onTap, child: Text(label));

  List<Widget> start() => [
    _title('File a screenshot'),
    const Text(
      'Read one holding at a time. Only the details you confirm can enter your family records.',
    ),
    _gap,
    _panel([
      const Text('From this phone', style: _strong),
      const SizedBox(height: 6),
      const Text('English · INR · PNG, JPEG or WebP', style: _small),
      _gap,
      Text(
        Platform.isIOS
            ? 'Grant access only to selected pictures. Pick a local screenshot you allowed.'
            : 'Choose an image on this phone. Look in Pictures or DCIM → Screenshots.',
      ),
      _gap,
      action('Choose local image', () => choose(false)),
      if (Platform.isAndroid) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.folder_outlined),
          onPressed: busy ? null : () => choose(false, screenshots: true),
          label: const Text('Open Screenshots folder'),
        ),
      ],
    ]),
    _gap,
    _panel([
      const Text('Practise with a sample', style: _strong),
      const SizedBox(height: 6),
      const Text(
        'Your phone reads the pixels in a new fictional statement.',
        style: _small,
      ),
      _gap,
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: example,
        decoration: const InputDecoration(
          labelText: 'Example',
          border: OutlineInputBorder(),
        ),
        items: [
          for (final name in examples.keys)
            DropdownMenuItem(value: name, child: Text(name)),
        ],
        onChanged: busy ? null : (v) => setState(() => example = v!),
      ),
      _gap,
      action('Try this example', () => choose(true)),
    ], color: _mint),
    _gap,
    const Text(
      'Fictional images only. Photos and keyboard services can work independently of Kutumba. Do not use real banking screenshots.',
      style: _small,
    ),
  ];

  List<Widget> trim() => [
    _title('Choose what to read'),
    const Text(
      'Drag a rectangle over the area to keep. Switch to Hide to cover private details before reading.',
    ),
    _gap,
    Wrap(
      spacing: 10,
      children: [
        ChoiceChip(
          label: const Text('Crop'),
          selected: !hiding,
          onSelected: (_) => setState(() => hiding = false),
        ),
        ChoiceChip(
          label: const Text('Hide'),
          selected: hiding,
          onSelected: (_) => setState(() => hiding = true),
        ),
        TextButton(
          onPressed: () => setState(() {
            if (masks.isNotEmpty) {
              masks.removeLast();
            } else {
              crop = const Area.all();
            }
          }),
          child: const Text('Undo'),
        ),
        TextButton(
          onPressed: () => setState(() {
            crop = const Area.all();
            masks.clear();
          }),
          child: const Text('Reset'),
        ),
      ],
    ),
    _gap,
    _ImageArea(
      picture!,
      crop,
      List.of(masks),
      hiding,
      (box) => setState(() {
        error = null;
        if (hiding) {
          if (masks.length < 20) {
            masks.add(box);
          } else {
            error = 'Use up to 20 covered areas.';
          }
        } else {
          crop = box;
        }
      }),
    ),
    _gap,
    Text('${masks.length} hidden areas · No image saved yet', style: _small),
    _gap,
    action('Read on this phone', analyze),
    TextButton(onPressed: reset, child: const Text('Discard image')),
  ];

  List<Widget> review() {
    final data = draft!;
    final matches = data.likely(c.records);
    final options =
        c.records
            .where(
              (r) =>
                  !r.archived &&
                  r != FamilyRecord.example &&
                  _copies(c, r).length == 1,
            )
            .toList()
          ..sort(
            (a, b) => (matches.contains(a) ? 0 : 1).compareTo(
              matches.contains(b) ? 0 : 1,
            ),
          );
    return [
      _title('Check the suggestions'),
      Text(duration!, style: _small),
      _gap,
      _panel([
        const Text('Image after edits', style: _strong),
        const Text(
          'Tap to enlarge. Check the digits and hidden areas.',
          style: _small,
        ),
        _gap,
        InkWell(
          onTap: () => _showFilingImage(context, jpeg!),
          child: Image.memory(
            jpeg!,
            height: 210,
            fit: BoxFit.contain,
            semanticLabel: 'Enlarge edited screenshot',
          ),
        ),
        TextButton(
          onPressed: () => setState(() {
            draft = null;
            if (jpeg != null) MemoryImage(jpeg!).evict();
            jpeg = null;
            error = null;
          }),
          child: const Text('Change crop or hide more'),
        ),
      ]),
      _gap,
      if (data.kind != null) ...[
        Text('Suggested type · ${data.kind!.label}', style: _strong),
        Text(data.kindLine!, style: _small),
      ],
      for (final note in data.notes)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(note, style: const TextStyle(color: _ochre)),
        ),
      _gap,
      _panel([
        const Text('Where should this go?', style: _strong),
        if (matches.isNotEmpty) ...[
          const Text(
            'Possible matches · Check before creating a record',
            style: TextStyle(color: _ochre),
          ),
          for (final r in matches)
            Text(
              '${r.name} · ${r.subtitle}${r.archived ? ' · Archived' : ''}${_copies(c, r).length > 1 ? ' · Resolve edits first' : ''}',
              style: _small,
            ),
        ],
        _gap,
        DropdownButtonFormField<String>(
          initialValue: target?.id ?? '',
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Destination',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('New record')),
            for (final r in options)
              DropdownMenuItem(
                value: r.id,
                child: Text(
                  '${r.name} · ${r.reference} · ${r['owner']}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (id) => setState(() {
            target = id == '' ? null : options.firstWhere((r) => r.id == id);
            checked.clear();
          }),
        ),
        if (target != null) ...[
          _gap,
          Text(
            'Updating ${target!.name} · ${target!.kind.label} · ${target!.currency}',
            style: _strong,
          ),
          Text(target!.subtitle),
          const Text(
            'Unselected fields stay as they are. Changing an amount without its date or a date without its amount clears the paired field for review.',
            style: _small,
          ),
          if (target!['asOf'].isNotEmpty &&
              data['asOf'].isNotEmpty &&
              data['asOf'].compareTo(target!['asOf']) < 0)
            const Text(
              'This statement is older than the existing balance.',
              style: TextStyle(color: _ochre),
            ),
        ],
      ], color: _mint),
      _gap,
      const Text('Select details to use', style: _strong),
      const Text(
        'Everything starts unchecked. You can edit each value on the next screen.',
        style: _small,
      ),
      if (data.suggestions.isEmpty)
        const Text('No clear fields found. Enter them manually.'),
      for (final entry in data.suggestions.entries)
        Builder(
          builder: (_) {
            final k = entry.key;
            final disabled =
                target != null &&
                ((amountFields.contains(k) && target!.currency != 'INR') ||
                    (!target!.kind.debt &&
                        ['paymentAmount', 'due'].contains(k)) ||
                    ((amountFields.contains(k) || dateFields.contains(k)) &&
                        data.kind != null &&
                        target!.kind != data.kind));
            final value = entry.value.value;
            return CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: checked.contains(k),
              onChanged: disabled
                  ? null
                  : (v) => setState(() {
                      if (v == true) {
                        checked.add(k);
                      } else {
                        checked.remove(k);
                      }
                    }),
              title: Text(
                '${recordFields[k]} · ${amountFields.contains(k) ? money(value, 'INR') : value}',
              ),
              subtitle: Text(
                [
                  'Read from “${entry.value.evidence}”',
                  if (target != null && target![k].isNotEmpty)
                    'Existing · ${target![k]}',
                  if (disabled) 'Type or currency differs. Review manually.',
                ].join('\n'),
              ),
            );
          },
        ),
      _gap,
      _panel([
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Keep edited image'),
            subtitle: Text(
              keep
                  ? 'This exact image will be shared and backed up.${target?.filing?.jpeg != null ? ' It replaces the previous image.' : ''}'
                  : 'Save details only. Any earlier attachment stays in place.',
            ),
            value: keep,
            onChanged: (v) => setState(() => keep = v),
          ),
        ),
        const Text(
          'The original stays in its source folder. A fingerprint helps spot repeat imports.',
          style: _small,
        ),
      ]),
      _gap,
      action('Review record', edit),
      TextButton(onPressed: reset, child: const Text('Discard draft')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final duplicate = recorded;
    return PopScope(
      canPop: !busy,
      child: KeyedSubtree(
        key: ValueKey(
          busy
              ? 'busy'
              : draft != null
              ? 'review'
              : picture != null
              ? 'trim'
              : 'start',
        ),
        child: _Page([
          if (error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(error!, style: const TextStyle(color: _ochre)),
            ),
            _gap,
          ],
          if (busy) ...[
            Text(progress!, style: _strong),
            _gap,
            const LinearProgressIndicator(),
          ] else if (picture == null)
            ...start()
          else if (duplicate.isNotEmpty) ...[
            _title('Already filed'),
            const Text(
              'This image belongs to an existing record. No new copy was added.',
            ),
            for (final r in duplicate) _row(context, c, r),
            _gap,
            action('Choose another image', reset),
          ] else if (draft == null)
            ...trim()
          else
            ...review(),
        ]),
      ),
    );
  }
}

class _ImageArea extends StatefulWidget {
  const _ImageArea(
    this.picture,
    this.crop,
    this.masks,
    this.hiding,
    this.commit,
  );
  final LocalPicture picture;
  final Area crop;
  final List<Area> masks;
  final bool hiding;
  final ValueChanged<Area> commit;
  @override
  State<_ImageArea> createState() => _ImageAreaState();
}

class _ImageAreaState extends State<_ImageArea> {
  Offset? first, last;
  @override
  Widget build(BuildContext context) {
    final source = widget.picture;
    return SizedBox(
      height: (MediaQuery.sizeOf(context).height * .57)
          .clamp(290, 570)
          .toDouble(),
      child: Center(
        child: AspectRatio(
          aspectRatio: source.width / source.height,
          child: LayoutBuilder(
            builder: (ctx, box) {
              Offset point(Offset p) => Offset(
                (p.dx / box.maxWidth).clamp(0, 1).toDouble(),
                (p.dy / box.maxHeight).clamp(0, 1).toDouble(),
              );
              Area? drag() {
                if (first == null || last == null) return null;
                final r = Rect.fromPoints(first!, last!);
                return Area(r.left, r.top, r.right, r.bottom);
              }

              final current = drag();
              return GestureDetector(
                onPanDown: (e) {
                  first = point(e.localPosition);
                },
                onPanUpdate: (e) =>
                    setState(() => last = point(e.localPosition)),
                onPanCancel: () => setState(() {
                  first = null;
                  last = null;
                }),
                onPanEnd: (_) {
                  final a = drag();
                  if (a != null && a.valid) widget.commit(a);
                  setState(() {
                    first = null;
                    last = null;
                  });
                },
                child: CustomPaint(
                  foregroundPainter: _Areas(
                    !widget.hiding && current != null ? current : widget.crop,
                    [
                      ...widget.masks,
                      if (widget.hiding && current != null) current,
                    ],
                  ),
                  child: Image.memory(
                    source.preview,
                    fit: BoxFit.fill,
                    semanticLabel: 'Drag to crop or hide an area',
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Areas extends CustomPainter {
  const _Areas(this.crop, this.masks);
  final Area crop;
  final List<Area> masks;
  @override
  void paint(Canvas canvas, Size size) {
    Rect rect(Area a) => Rect.fromLTRB(
      a.left * size.width,
      a.top * size.height,
      a.right * size.width,
      a.bottom * size.height,
    );
    final r = rect(crop);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(r),
      Paint()..color = const Color(0x99000000),
    );
    for (final mask in masks) {
      canvas.drawRect(rect(mask), Paint()..color = Colors.black);
    }
    canvas.drawRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _jade,
    );
  }

  @override
  bool shouldRepaint(_Areas oldDelegate) => true;
}
