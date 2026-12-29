# ToneBench

ToneBench is a sound analyzer for Android, built with Flutter. It shows live sound, measures rooms and speakers, reads loudness, tunes instruments and plays test tones. It has no ads and no tracking, and all measuring happens on the phone.

## What it does

| Tab | Free | Pro (one payment) |
| --- | --- | --- |
| Sound | Spectrum, waterfall, scope, full-screen charts, movable labels, readout cursor, PNG and CSV export | Record and replay |
| Room | Sweep measurement with a quality check, response, echoes, RT60, EDT, C50, C80, echo time by pitch | Averaged sweeps, projects with notes, before and after, reliability shading, own target line, PDF report, FRD export |
| Meter | A, C and Z loudness, Leq, one-minute history, tuner, strongest tones | |
| Generator | Sine, square, triangle, sawtooth, pink, white, brown and notched noise, polarity click | |
| Tools | Room resonances, engine and fan speed, distortion, 31 bands, noise log | Automatic EQ (Equalizer APO text and a convolution WAV), audio files |

Raw microphone sound, microphone choice and microphone correction files are in Settings.

The interface is written in English and translated to Hindi, Spanish, Portuguese, German, French, Japanese, Korean, Indonesian and Swedish.

## Limits

A phone is not a certified sound level meter. Loudness is an estimate until it is matched to a real meter, and phone microphones hear deep bass poorly. Demo results are always marked as demo.

## Code layout

- `lib/dsp`: signal processing (FFT, sweeps, decay, EQ, files) with no Flutter UI
- `lib/services`: microphone, playback, storage, purchases, export and reports
- `lib/screens`, `lib/widgets`: the interface
- `lib/l10n`: translations, keyed by the English text
- `android/app/src/main/kotlin`: microphone list, keep screen on and audio file decoding

## Build

```bash
flutter pub get
flutter test
flutter build apk --release
```

Without `android/key.properties` the APK is signed with the debug key and is only for testing.

### Bundle for Google Play

1. Create an upload key and copy `android/key.properties.example` to `android/key.properties`. Never commit the key or this file.
2. Run `flutter build appbundle --release`. It stops with a message if the key is missing.

GitHub Actions also builds the bundle when these repository secrets exist: `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` and `ANDROID_KEY_ALIAS`.

In Play Console, create one in-app product with the ID `tonebench_pro_lifetime`.

Store text is in `fastlane/metadata/android`. The store icon, feature graphic and privacy policy are in `store_assets`.
