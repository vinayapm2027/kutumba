import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutumba/controller.dart';
import 'package:kutumba/sample.dart';
import 'package:kutumba/ui.dart';

class _Trial extends ChangeNotifier implements TrialController {
  @override
  TrialStage stage = TrialStage.home;
  @override
  bool storageFailure = false;
  @override
  bool isHost = false;
  @override
  bool pending = false;
  @override
  Uint8List? statement;
  @override
  bool get hasLoan => statement != null;
  @override
  DateTime? lastSync;
  @override
  String address = '192.168.1.8';
  @override
  String code = '0123 A1B2 C3D4 E5F6';
  @override
  String error = 'Trial interrupted';
  int cancellations = 0;

  void show(TrialStage value) {
    stage = value;
    notifyListeners();
  }

  @override
  Future<void> load() async {
    storageFailure = false;
    show(TrialStage.home);
  }

  @override
  Future<void> addSample() async {
    // A one-pixel PNG keeps widget tests independent of files and platforms.
    // The sample tests verify the actual statement asset separately.
    statement = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
      '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    pending = true;
    show(TrialStage.home);
  }

  @override
  Future<void> host() async {
    isHost = true;
    show(TrialStage.hosting);
  }

  @override
  Future<void> join(String input) async {
    address = input;
    isHost = false;
    show(TrialStage.verifying);
  }

  @override
  Future<void> confirm() async => show(TrialStage.transferring);

  @override
  void cancel() {
    cancellations++;
    show(TrialStage.home);
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Emergency actions have accessible labels and touch targets', (
    tester,
  ) async {
    final c = _Trial();
    await c.addSample();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await _tap(tester, 'Start here');
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  });

  testWidgets('Emergency view opens the local sample image without sync', (
    tester,
  ) async {
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    expect(find.text('No completed sync yet'), findsOneWidget);
    await _tap(tester, 'Add sample loan');
    expect(find.text('1 change waiting here'), findsOneWidget);
    expect(find.text(SampleLoan.balance), findsNothing);
    await _tap(tester, 'Start here');
    expect(find.text(SampleLoan.instalment), findsOneWidget);
    expect(find.textContaining(SampleLoan.due), findsOneWidget);
    expect(find.text(SampleLoan.location), findsOneWidget);
    expect(find.text(SampleLoan.contact), findsOneWidget);
    await _tap(tester, 'View statement');
    final image = tester.widget<Image>(find.byType(Image)).image as MemoryImage;
    expect(image.bytes, same(c.statement));
    await _tap(tester, 'Back');
    await _tap(tester, 'Back');
    await _tap(tester, SampleLoan.name);
    expect(find.text(SampleLoan.balance), findsOneWidget);
    expect(find.textContaining(SampleLoan.asOf), findsOneWidget);
    expect(c.lastSync, isNull);
  });

  testWidgets('Host can retry and the system back action stops listening', (
    tester,
  ) async {
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await _tap(tester, 'Sync now');
    await _tap(tester, 'Host sync');
    expect(find.text(c.address), findsOneWidget);
    c.show(TrialStage.failure);
    await tester.pump();
    expect(find.text(c.error), findsOneWidget);
    await _tap(tester, 'Try again');
    await _tap(tester, 'Host sync');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(c.stage, TrialStage.home);
    expect(c.cancellations, 2);
    expect(find.text('No completed sync yet'), findsOneWidget);
  });

  testWidgets('Join validates the address and cancels a mismatched code', (
    tester,
  ) async {
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await _tap(tester, 'Sync now');
    await tester.enterText(find.byType(EditableText), '999.1.2.3');
    await _tap(tester, 'Join sync');
    expect(find.textContaining('separated by dots'), findsOneWidget);
    expect(c.stage, TrialStage.home);
    await tester.enterText(find.byType(EditableText), '192.168.1.42');
    await _tap(tester, 'Join sync');
    expect(c.address, '192.168.1.42');
    for (final group in c.code.split(' ')) {
      expect(find.text(group), findsOneWidget);
    }
    await _tap(tester, 'Codes differ · Cancel');
    expect(c.cancellations, 1);
    expect(find.text('Sync complete'), findsNothing);
  });

  testWidgets('Compact display with large text waits for confirmed success', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = _Trial();
    await tester.pumpWidget(KutumbaApp(controller: c));
    await _tap(tester, 'Add sample loan');
    await _tap(tester, 'Sync now');
    await _tap(tester, 'Host sync');
    c.show(TrialStage.verifying);
    await tester.pumpAndSettle();
    final confirm = find.text('Codes match');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pump();
    expect(c.stage, TrialStage.transferring);
    expect(find.text('Sync complete'), findsNothing);
    c.lastSync = DateTime(2027, 1, 30, 9, 10);
    c.pending = false;
    c.show(TrialStage.success);
    await tester.pumpAndSettle();
    expect(find.text('Sync complete'), findsOneWidget);
    await _tap(tester, 'Return to family records');
    expect(find.textContaining('Last sync'), findsOneWidget);
    expect(find.text('No changes waiting here'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'A storage failure offers reload instead of an empty record list',
    (tester) async {
      final c = _Trial()..stage = TrialStage.loading;
      await tester.pumpWidget(KutumbaApp(controller: c));
      expect(find.text('Opening family records'), findsOneWidget);
      c.storageFailure = true;
      c.show(TrialStage.failure);
      await tester.pump();
      expect(find.text('Add sample loan'), findsNothing);
      await _tap(tester, 'Reload records');
      expect(find.text('Add sample loan'), findsOneWidget);
    },
  );
}
