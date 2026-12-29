import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers the audio plugin calls that unit tests cannot reach: no microphone
/// permission, and playback that does nothing.
void installFakeAudioPlugins() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('com.llfbandit.record/messages'),
    (call) async => switch (call.method) {
      'hasPermission' || 'isRecording' => false,
      'listInputDevices' => <Object?>[],
      _ => null,
    },
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('xyz.luan/audioplayers.global'),
    (_) async => null,
  );
  messenger.setMockStreamHandler(
    const EventChannel('xyz.luan/audioplayers.global/events'),
    MockStreamHandler.inline(onListen: (_, _) {}),
  );
  final events = <String, MockStreamHandlerEventSink>{};
  messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
    final id = (call.arguments as Map)['playerId'] as String;
    if (call.method == 'create') {
      messenger.setMockStreamHandler(
        EventChannel('xyz.luan/audioplayers/events/$id'),
        MockStreamHandler.inline(
          onListen: (_, sink) {
            events[id] = sink;
          },
        ),
      );
    } else if (call.method.startsWith('setSource')) {
      events[id]?.success({'event': 'audio.onPrepared', 'value': true});
    } else if (call.method == 'seek') {
      events[id]?.success({'event': 'audio.onSeekComplete'});
    }
    return null;
  });
}
