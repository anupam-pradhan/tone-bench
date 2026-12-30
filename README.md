# ToneBench

ToneBench is a sound analyzer for Android, built with Flutter. It shows live sound, measures rooms and speakers, reads loudness, tunes instruments and plays test tones. It has no ads and no tracking, and all measuring happens on the phone.

## What it does

| Tab | Free | Pro (one payment) |
| --- | --- | --- |
| Sound | Spectrum, waterfall, scope, full-screen charts, movable labels, readout cursor, PNG and CSV export | Record and replay |
| Room | Sweep measurement with a quality check, response, echoes, RT60, EDT, C50, C80, echo time by pitch | Averaged sweeps, projects with notes, before and after, reliability shading, own target line, PDF report, FRD export |
| Meter | A, C and Z loudness, Leq, one-minute history, comparison with everyday sounds | |
| Generator | Sine, square, triangle, sawtooth, pink, white, brown and notched noise, polarity click | |
| Tools | Room resonances, engine and fan speed, distortion, 31 bands, tuner, speaker match, feedback finder, noise log with the screen off and a PDF report | Automatic EQ (Equalizer APO text and a convolution WAV), audio files |

Raw microphone sound, microphone choice and microphone correction files are in Settings.

The interface is written in English and translated to Hindi, Spanish, Portuguese, German, French, Japanese, Korean, Indonesian and Swedish.

## Limits

A phone is not a certified sound level meter. Loudness is an estimate until it is matched to a real meter, and phone microphones hear deep bass poorly. Demo results are always marked as demo.

## Code layout

- `lib/dsp`: signal processing (FFT, sweeps, decay, EQ, files) with no Flutter UI
- `lib/services`: microphone, playback, storage, purchases, export and reports
- `lib/screens`, `lib/widgets`: the interface
- `lib/l10n`: translations, keyed by the English text
- `android/app/src/main/kotlin`: microphone list, noise log service, keep screen on and audio file decoding

## Build

```bash
flutter pub get
flutter test
flutter build apk --release   # signed with the debug key, only for testing
```

### Bundle for Google Play

`flutter build appbundle --release` signs with `android/key.properties`, or with `~/.android-keys/tonebench-upload.env` if that file exists. Neither belongs in the repository. With `TONEBENCH_UNSIGNED=1` the bundle is left unsigned, so it can be built on another computer and signed later on the one that holds the key.

The package name is `com.tonebench.app`. In Play Console, create one in-app product with the ID `tonebench_pro_lifetime`.

Store text is in `fastlane/metadata/android`. `tool/screens_to_png_test.dart` draws the main screens to picture files.
