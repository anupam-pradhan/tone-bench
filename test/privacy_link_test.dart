import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tonebench/services/device_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.tonebench.app/device');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('opens the ToneBench privacy policy page', () async {
    MethodCall? sent;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent = call;
      return true;
    });

    expect(await DeviceService.openPrivacyPolicy(), isTrue);
    expect(sent?.method, 'openWebPage');
    expect(sent?.arguments, {'url': DeviceService.privacyPolicyUrl});
    expect(Uri.parse(DeviceService.privacyPolicyUrl).scheme, 'https');
  });

  test('reports false when no browser can open the page', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'service'),
    );
    expect(await DeviceService.openPrivacyPolicy(), isFalse);
  });
}
