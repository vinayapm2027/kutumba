import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'sample.dart';

const _jade = Color(0xff125a49);
const _ink = Color(0xff162e29);
const _dim = Color(0xff516761);
const _mint = Color(0xffe4f2ea);
const _sand = Color(0xfffcf0db);
const _ochre = Color(0xff8f501f);
const _gap = SizedBox(height: 16);
const _small = TextStyle(fontSize: 14, color: _dim, height: 1.4);
const _strong = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
const _radius = BorderRadius.all(Radius.circular(18));

class KutumbaApp extends StatelessWidget {
  const KutumbaApp({super.key, required this.controller});
  final TrialController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kutumba',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xfffcfbf7),
        colorScheme: ColorScheme.fromSeed(seedColor: _jade).copyWith(
          primary: _jade,
          onSurface: _ink,
          secondaryContainer: _mint,
          onSecondaryContainer: _jade,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            shape: const RoundedRectangleBorder(borderRadius: _radius),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      home: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => _Page(_home(context, controller)),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page(this.children, {this.step});
  final List<Widget> children;
  final TrialStage? step;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            key: ValueKey(step),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    if (ModalRoute.isFirstOf(context) == false)
                      TextButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: Text(
                          step == null ||
                                  step == TrialStage.home ||
                                  step == TrialStage.success ||
                                  step == TrialStage.failure
                              ? 'Back'
                              : 'Cancel sync',
                        ),
                      )
                    else
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CustomPaint(size: Size.square(30), painter: _Leaf()),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Kutumba',
                              style: TextStyle(
                                fontSize: 24,
                                letterSpacing: -0.8,
                                fontWeight: FontWeight.w700,
                                color: _jade,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: _mint,
                        borderRadius: _radius,
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          'Trial · Fictional data',
                          style: TextStyle(
                            color: _jade,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                _gap,
                ...children,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _title(String text) => Semantics(
  header: true,
  liveRegion: true,
  child: Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.6,
      ),
    ),
  ),
);

Widget _panel(List<Widget> content, {Color color = Colors.white}) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: color,
    borderRadius: _radius,
    border: Border.all(
      color: color == Colors.white ? const Color(0xffdde5dd) : color,
    ),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: content,
  ),
);

Widget _field(String label, String value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(label, style: _small),
    const SizedBox(height: 4),
    Text(value, style: _strong),
  ],
);

String _lastSync(BuildContext context, TrialController c) {
  final date = c.lastSync?.toLocal();
  if (date == null) return 'No completed sync yet';
  final day = MaterialLocalizations.of(context).formatShortDate(date);
  return 'Last sync · $day · ${TimeOfDay.fromDateTime(date).format(context)}';
}

Future<void> _open(BuildContext context, WidgetBuilder builder) =>
    Navigator.push<void>(context, MaterialPageRoute<void>(builder: builder));

List<Widget> _home(BuildContext context, TrialController c) {
  if (c.stage == TrialStage.loading) return _busy('Opening family records');
  if (c.stage == TrialStage.failure && c.storageFailure) {
    return [
      _title('Check local storage'),
      Text(c.error),
      _gap,
      FilledButton(onPressed: c.load, child: const Text('Reload records')),
    ];
  }
  return [
    Semantics(
      button: true,
      child: _Hero(
        onOpen: () =>
            _open(context, (context) => _record(context, c, urgent: true)),
      ),
    ),
    const SizedBox(height: 24),
    const Text('Family records', style: _strong),
    const SizedBox(height: 10),
    if (c.hasLoan)
      Semantics(
        button: true,
        child: Material(
          color: Colors.white,
          borderRadius: _radius,
          child: InkWell(
            borderRadius: _radius,
            onTap: () => _open(context, (context) => _record(context, c)),
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: _sand,
                    child: Icon(Icons.home_outlined, color: _ochre),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(SampleLoan.name, style: _strong),
                        Text(
                          '${SampleLoan.bank} · Due ${SampleLoan.due}',
                          style: _small,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: _dim),
                ],
              ),
            ),
          ),
        ),
      )
    else
      _panel([
        const Text('No records on this phone yet.', style: _strong),
        const SizedBox(height: 6),
        const Text(
          'Add the sample loan on one phone. Leave the other empty '
          'and choose Sync now on both phones.',
          style: _small,
        ),
        _gap,
        FilledButton.icon(
          onPressed: c.addSample,
          icon: const Icon(Icons.add),
          label: const Text('Add sample loan'),
        ),
      ]),
    const Divider(height: 36, color: Color(0xffdde5dd)),
    Text(
      c.pending ? '1 change waiting here' : 'No changes waiting here',
      style: _strong.copyWith(color: c.pending ? _ochre : _ink),
    ),
    Text(_lastSync(context, c), style: _small),
    _gap,
    FilledButton.tonalIcon(
      onPressed: () async {
        await _open(
          context,
          (_) => ListenableBuilder(
            listenable: c,
            builder: (context, _) =>
                _Page(_exchange(context, c), step: c.stage),
          ),
        );
        c.cancel();
      },
      icon: const Icon(Icons.sync_rounded),
      label: const Text('Sync now'),
    ),
  ];
}

Widget _record(BuildContext context, TrialController c, {bool urgent = false}) {
  if (!c.hasLoan) {
    return _Page([
      _title('Start here'),
      const Text('This phone has no records yet.'),
      _gap,
      const Text(
        'Go back and add the sample loan, or sync with the phone '
        'that has it. Then come back here to find the next payment, '
        'the original documents and who can help.',
        style: _small,
      ),
    ]);
  }
  final image = c.statement;
  return _Page([
    _title(urgent ? 'Start here' : SampleLoan.name),
    Text(
      urgent
          ? '${SampleLoan.name} · ${SampleLoan.reference}'
          : '${SampleLoan.bank} · ${SampleLoan.reference}',
      style: _small,
    ),
    _gap,
    _panel([
      const Text(
        'Next instalment · ${SampleLoan.due}',
        style: TextStyle(color: _ochre),
      ),
      const Text(
        SampleLoan.instalment,
        style: TextStyle(
          fontSize: 25,
          color: _ochre,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 6),
      const Text(SampleLoan.payment, style: TextStyle(color: _ochre)),
    ], color: _sand),
    _gap,
    _panel([
      _field('Original documents', SampleLoan.location),
      const Divider(height: 26),
      _field('Who can help', SampleLoan.contact),
      if (!urgent) ...[
        const Divider(height: 26),
        _field('Outstanding balance · ${SampleLoan.asOf}', SampleLoan.balance),
      ],
    ]),
    _gap,
    if (image == null)
      const Text('Statement unavailable on this phone.', style: _small)
    else
      FilledButton.tonalIcon(
        icon: const Icon(Icons.description_outlined),
        label: const Text('View statement'),
        onPressed: () => _open(
          context,
          (_) => _Page([
            _title('Loan statement'),
            const Text('Sample image · Pinch to zoom', style: _small),
            _gap,
            InteractiveViewer(
              maxScale: 5,
              child: Image.memory(
                image,
                semanticLabel:
                    '${SampleLoan.name}, ${SampleLoan.bank}, ${SampleLoan.reference}. '
                    '${SampleLoan.balance} outstanding as of ${SampleLoan.asOf}. '
                    '${SampleLoan.instalment} due ${SampleLoan.due}.',
                errorBuilder: (_, _, _) =>
                    const Text('The statement could not be opened.'),
              ),
            ),
          ]),
        ),
      ),
    _gap,
    Text(_lastSync(context, c), style: _small),
  ]);
}

List<Widget> _busy(String label, {String hint = 'Keep Kutumba open.'}) => [
  _title(label),
  _gap,
  const LinearProgressIndicator(),
  _gap,
  Text(hint, style: _small),
];

List<Widget> _exchange(BuildContext context, TrialController c) {
  switch (c.stage) {
    case TrialStage.home:
      return [
        _title('Sync nearby'),
        const Text(
          'Connect both phones to the same local Wi-Fi and keep both apps '
          'open. The trial exchanges only the sample loan and statement.',
        ),
        _gap,
        _panel([
          const Text('On one phone', style: _strong),
          const Text('Show this phone’s address.', style: _small),
          _gap,
          FilledButton.icon(
            onPressed: c.host,
            icon: const Icon(Icons.wifi),
            label: const Text('Host sync'),
          ),
        ]),
        _gap,
        _panel([
          const Text('On the other phone', style: _strong),
          const Text('Enter the address on the host’s screen.', style: _small),
          _gap,
          _JoinForm(c.join),
        ]),
      ];
    case TrialStage.loading:
    case TrialStage.opening:
      return _busy('Starting sync');
    case TrialStage.hosting:
      return [
        _title('Waiting for the other phone'),
        const Text(
          'On the other phone, choose Sync now. Enter this address '
          'and tap Join sync.',
        ),
        _gap,
        _panel([_field('Host address', c.address)], color: _mint),
        _gap,
        const Text(
          'Keep both apps open until the exchange finishes.',
          style: _small,
        ),
      ];
    case TrialStage.joining:
      return _busy('Connecting to the host');
    case TrialStage.verifying:
      return [
        _title('Compare both screens'),
        const Text(
          'Check every letter and number. Confirm on both phones only '
          'if the codes match.',
        ),
        _gap,
        _panel([
          const Text(
            'Verification code',
            textAlign: TextAlign.center,
            style: _small,
          ),
          _matchCode(c.code),
        ], color: _mint),
        _gap,
        FilledButton(onPressed: c.confirm, child: const Text('Codes match')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Codes differ · Cancel'),
        ),
      ];
    case TrialStage.transferring:
      return _busy(
        'Finishing sync',
        hint: 'Confirm the code on both phones and keep both apps open.',
      );
    case TrialStage.success:
      return [
        const Icon(Icons.check_circle_outline_rounded, color: _jade, size: 52),
        _gap,
        _title('Sync complete'),
        Text(_lastSync(context, c), style: _small),
        _gap,
        _panel([
          Text(
            c.hasLoan
                ? 'Sample loan and statement on this phone'
                : 'No sample loan to share yet',
            style: _strong,
          ),
        ], color: _mint),
        _gap,
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Return to family records'),
        ),
      ];
    case TrialStage.failure:
      return [
        _title('Sync incomplete'),
        Text(c.error),
        _gap,
        FilledButton.icon(
          onPressed: c.cancel,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ];
  }
}

Widget _matchCode(String code) => Semantics(
  label: code.split('').join(' '),
  excludeSemantics: true,
  child: LayoutBuilder(
    builder: (context, box) {
      final wide =
          box.maxWidth >= MediaQuery.textScalerOf(context).scale(26) * 7;
      return Wrap(
        alignment: WrapAlignment.center,
        children: [
          for (final group in code.split(' '))
            SizedBox(
              width: wide ? box.maxWidth / 2 : box.maxWidth,
              child: Text(
                group,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  color: _jade,
                ),
              ),
            ),
        ],
      );
    },
  ),
);

class _JoinForm extends StatefulWidget {
  const _JoinForm(this.join);
  final Future<void> Function(String) join;

  @override
  State<_JoinForm> createState() => _JoinFormState();
}

class _JoinFormState extends State<_JoinForm> {
  final _fieldKey = GlobalKey<FormFieldState<String>>();

  void _submit() {
    final field = _fieldKey.currentState!;
    if (field.validate()) widget.join(field.value!);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        key: _fieldKey,
        decoration: const InputDecoration(
          labelText: 'Host address',
          hintText: '192.168.1.4',
          border: OutlineInputBorder(),
          errorMaxLines: 3,
        ),
        keyboardType: TextInputType.url,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          LengthLimitingTextInputFormatter(15),
        ],
        validator: (value) {
          final parts = (value ?? '').split('.');
          if (parts.length != 4 ||
              parts.any(
                (s) => s.length > 3 || (int.tryParse(s) ?? 256) > 255,
              )) {
            return 'Enter four numbers separated by dots.';
          }
          return null;
        },
        onFieldSubmitted: (_) => _submit(),
      ),
      _gap,
      FilledButton.tonalIcon(
        onPressed: _submit,
        icon: const Icon(Icons.login_rounded),
        label: const Text('Join sync'),
      ),
    ],
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff154f44),
    borderRadius: _radius,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: LayoutBuilder(
        builder: (context, box) {
          final largeText = MediaQuery.textScalerOf(context).scale(28) > 34;
          final width = box.maxWidth * (largeText ? .27 : .42);
          return Stack(
            children: [
              Positioned(
                right: 0,
                bottom: 0,
                child: CustomPaint(
                  size: Size(width, width * .82),
                  painter: const _House(),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(18, 18, width, 20),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'IN AN EMERGENCY',
                      style: TextStyle(
                        color: Color(0xfff7cc8b),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Start here',
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 28,
                            color: Color(0xfffffae9),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: Color(0xfffffae9),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Next payment, contacts and original documents',
                      style: TextStyle(color: Color(0xffd6ede2), height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _Leaf extends CustomPainter {
  const _Leaf();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 36, size.height / 36);
    final leaves = Path()
      ..moveTo(18, 1)
      ..cubicTo(10, 8, 10, 13, 18, 20)
      ..cubicTo(26, 13, 26, 8, 18, 1)
      ..moveTo(2, 10)
      ..cubicTo(1, 20, 6, 25, 16, 26)
      ..cubicTo(16, 17, 10, 11, 2, 10)
      ..moveTo(34, 10)
      ..cubicTo(35, 20, 30, 25, 20, 26)
      ..cubicTo(20, 17, 26, 11, 34, 10);
    final base = Path()
      ..moveTo(18, 30)
      ..quadraticBezierTo(11, 26, 3, 28)
      ..quadraticBezierTo(8, 35, 18, 35)
      ..quadraticBezierTo(28, 35, 33, 28)
      ..quadraticBezierTo(25, 26, 18, 30);
    canvas.drawPath(leaves, Paint()..color = _jade);
    canvas.drawPath(base, Paint()..color = const Color(0xffc58432));
  }

  @override
  bool shouldRepaint(_Leaf oldDelegate) => false;
}

class _House extends CustomPainter {
  const _House();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 150, size.height / 124);
    canvas.drawCircle(
      const Offset(101, 44),
      25,
      Paint()..color = const Color(0xfff9c26b),
    );
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.2
      ..color = const Color(0x99b7dcd0);
    final hills = Path()
      ..moveTo(2, 88)
      ..quadraticBezierTo(32, 63, 108, 95)
      ..moveTo(2, 96)
      ..quadraticBezierTo(38, 72, 103, 103)
      ..moveTo(8, 102)
      ..quadraticBezierTo(61, 79, 116, 115)
      ..moveTo(30, 105)
      ..quadraticBezierTo(56, 93, 91, 116)
      ..moveTo(67, 110)
      ..quadraticBezierTo(117, 62, 169, 74)
      ..moveTo(78, 114)
      ..quadraticBezierTo(120, 77, 162, 83)
      ..moveTo(97, 115)
      ..quadraticBezierTo(136, 91, 165, 93)
      ..moveTo(119, 114)
      ..quadraticBezierTo(137, 104, 166, 102);
    canvas.drawPath(hills, pen);
    final house = Path()
      ..moveTo(52, 87)
      ..lineTo(52, 59)
      ..lineTo(79, 37)
      ..lineTo(107, 59)
      ..lineTo(107, 84)
      ..lineTo(85, 94)
      ..close();
    canvas.drawPath(house, Paint()..color = const Color(0xff205c50));
    pen.color = const Color(0xffb7dcd0);
    canvas.drawPath(house, pen);
    final trees = Path()
      ..moveTo(27, 80)
      ..lineTo(27, 66)
      ..moveTo(26, 76)
      ..quadraticBezierTo(8, 69, 27, 42)
      ..quadraticBezierTo(45, 69, 27, 76)
      ..moveTo(124, 80)
      ..lineTo(124, 65)
      ..moveTo(124, 72)
      ..quadraticBezierTo(110, 66, 124, 44)
      ..quadraticBezierTo(138, 66, 124, 72)
      ..moveTo(39, 25)
      ..quadraticBezierTo(44, 24, 47, 28)
      ..quadraticBezierTo(49, 23, 55, 22)
      ..moveTo(60, 15)
      ..quadraticBezierTo(64, 14, 66, 17)
      ..quadraticBezierTo(68, 13, 72, 13);
    canvas.drawPath(trees, pen);
    final roof = Path()
      ..moveTo(41, 66)
      ..lineTo(79, 35)
      ..lineTo(117, 66)
      ..moveTo(61, 87)
      ..lineTo(61, 64)
      ..lineTo(79, 49)
      ..lineTo(98, 64)
      ..lineTo(98, 86)
      ..moveTo(73, 88)
      ..lineTo(73, 73)
      ..cubicTo(73, 65, 85, 65, 85, 73)
      ..lineTo(85, 93);
    pen
      ..color = const Color(0xfffff4d7)
      ..strokeWidth = 1.9;
    canvas.drawPath(roof, pen);
  }

  @override
  bool shouldRepaint(_House oldDelegate) => false;
}
