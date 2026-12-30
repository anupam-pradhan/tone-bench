import 'dart:async';
import 'dart:typed_data';

import 'package:tonebench/dsp/demo_signal_source.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/audio_engine.dart';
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

/// What the pretend microphone hears, by time in seconds. Null plays music.
double Function(double t)? microphoneHears;

/// The settings the app last started the pretend microphone with.
Map<Object?, Object?>? lastMicrophoneConfig;

/// A microphone that hears music, or one steady tone.
void installFakeMicrophone() {
  installFakeAudioPlugins();
  final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
  final music = DemoSignalSource(sampleRate: AudioEngine.sampleRate);
  messenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (
    call,
  ) async {
    if (call.method == 'startStream') lastMicrophoneConfig = call.arguments as Map;
    if (call.method == 'create') {
      final id = (call.arguments as Map)['recorderId'];
      Timer? feed;
      var n = 0;
      messenger.setMockStreamHandler(
        EventChannel('com.llfbandit.record/events/$id'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      messenger.setMockStreamHandler(
        EventChannel('com.llfbandit.record/eventsRecord/$id'),
        MockStreamHandler.inline(
          onListen: (_, sink) {
            final block = Float64List(2048);
            feed = Timer.periodic(const Duration(milliseconds: 42), (_) {
              final tone = microphoneHears;
              if (tone == null) music.nextBlock(block, DemoPreset.musicMix);
              final pcm = Int16List(block.length);
              for (int i = 0; i < block.length; i++, n++) {
                final v = tone == null ? block[i] : tone(n / AudioEngine.sampleRate);
                pcm[i] = (v.clamp(-1.0, 1.0) * 32767).round();
              }
              sink.success(pcm.buffer.asUint8List());
            });
          },
          onCancel: (_) => feed?.cancel(),
        ),
      );
    }
    return switch (call.method) {
      'hasPermission' || 'isRecording' => true,
      'listInputDevices' => <Object?>[],
      _ => null,
    };
  });
}
