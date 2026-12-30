import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/screens/pro_page.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';

import 'fake_plugins.dart';

void main() {
  BillingService service() =>
      BillingService(reviewerCodeHash: sha256.convert(utf8.encode('TEST2345')).toString());

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    installFakeAudioPlugins();
    SharedPreferences.setMockInitialValues({});
  });

  test('the right code opens Pro and keeps it after a restart', () async {
    final billing = service();
    expect(await billing.unlockForReview(' test-2345 '), isTrue);
    expect(billing.isPro, isTrue);

    final restarted = service();
    await restarted.initialize();
    expect(restarted.isPro, isTrue);
  });

  test('a wrong or empty code opens nothing', () async {
    final billing = service();
    expect(await billing.unlockForReview('TEST2346'), isFalse);
    expect(await billing.unlockForReview(''), isFalse);
    expect(billing.isPro, isFalse);
  });

  testWidgets('holding the offer title asks for the code and opens Pro', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final billing = service();
    await tester.pumpWidget(
      MaterialApp(
        home: ProPage(billing: billing, engine: AudioEngine()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Buy once, keep forever'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'TEST-2345');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(billing.isPro, isTrue);
    expect(find.text('Buy once, keep forever'), findsNothing);
  });
}
