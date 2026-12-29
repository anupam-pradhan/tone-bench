# SpectralScan Pro — Android Audio Spectrum Analyzer (Flutter)

A flagship, offline-first, ad-free **Android** real-time audio spectrum analyzer, spectrogram waterfall, acoustic sine sweep / impulse response suite, SPL safety meter, musical tuner, and tinnitus relief generator built with modern Flutter.

## Key Features
- **Live RTA + Split Waterfall View**
  - High-speed Radix-2 Cooley-Tukey FFT (`1024`–`16384` pt, 5 window functions: Hann, Hamming, Blackman-Harris, Flat-Top, Rect)
  - Display modes: **Smooth FFT Line**, **ISO 31-Band 1/3-Octave Bars**, or **Both**
  - **Split Dual View**: Real-time RTA on top + scrolling spectrogram waterfall below (toggleable)
  - Dual time smoothing (Fast + Slow Average) & O(N) prefix-sum fractional-octave smoothing (`Off`, `1/48`–`1/1`)
  - **Peak Hold** with **Off / Manual Hold / Auto Decay** & one-tap **Reset** button
  - **Freeze / Pause** keeps the last spectrum visible for cursor inspection and export
  - 50/60 Hz hum harmonic markers, dominant peak note badge, pinch-to-zoom & precision Cursor mode
- **Spectrogram Waterfall**
  - 6 scientific colormaps (Inferno, Cyan Ice, Viridis, Magma, Emerald, Amber CRT)
  - Log / Linear frequency grid, auto/manual dB range, timescale & colorbar, zoom & cursor readout
- **Sine Sweep & Room Health**
  - Farina exponential logarithmic sine sweep (`20 Hz`–`20 kHz`, `L` / `R` / `L+R`, `2s` / `3s` / `5s`)
  - Matched-filter FFT deconvolution producing frequency response & impulse response
  - **Room Acoustic Health Card**: Flatness (`±dB`), Low-End `-3 dB` extension, and worst bass room mode
  - Multi-curve overlays, **A − B difference curve**, target curves (Flat, Harman Room, Cinema X-Curve)
  - Custom mic calibration file import (`.cal` / `.txt` / `.csv` — REW / UMIK-1 compatible)
- **Impulse Response & Acoustic Metrics**
  - **ETC (dB)** with **Schroeder Energy Decay Curve (EDC)** overlay & **Linear** waveform view
  - Automatic **First Early Reflection** detector (`ms` & distance in meters)
  - Computed **RT60**, **EDT**, **C50 (Speech)**, **C80 (Music)**, and **SNR**
- **SPL / LAeq Meter & Musical Tuner**
  - Animated arc SPL gauge (`dBA` / `dBC` / `dBZ`), Fast, Slow, Peak Hold, Crest Factor & **LAeq**
  - Live **60-second SPL Exposure History** chart with WHO `85 dBA` safety line
  - Pitch & hum detector with cents tuning bar, top 4 clickable harmonics & one-tap **Match Tone**
- **Signal, Polarity & Tinnitus Therapy Generator**
  - Pink, White, Brown noise + **RBJ Biquad Notched Tinnitus Relief Noise**
  - **Speaker Polarity Check Pulse** (2 Hz asymmetric positive pulse)
  - Sine, Square, Triangle, Sawtooth waveforms with L / R / L+R stereo routing & safety limiter
- **Exports & Privacy**
  - Export **PNG screenshot**, **CSV spectrum/sweep**, and **`.FRD` crossover data** (REW / VituixCAD)
  - **Zero ads**, **zero trackers**, **100% offline** RAM-only processing, and automatic background mic release
- **6 Studio Themes** (default: **Obsidian Cyan**, plus Graphite Amber, Emerald Lab, Midnight Cobalt, Aurora Violet, Precision Light)

## Build & Google Play Release Setup
1. Fetch dependencies and test:
   ```bash
   flutter pub get
   flutter test
   ```
2. Configure release signing:
   ```bash
   cp android/key.properties.example android/key.properties
   # Edit android/key.properties with your upload keystore credentials
   ```
3. Build Android App Bundle (`.aab`) for Google Play Console:
   ```bash
   flutter build appbundle --release
   ```
   Or build an APK for direct install/testing:
   ```bash
   flutter build apk --release
   ```

## Play Store Assets Included
- `store_assets/play_store_icon_512.png` (512×512 full-bleed app icon)
- `store_assets/play_store_feature_1024x500.png` (1024×500 feature graphic)
- Generated Android launcher icons across `mipmap-mdpi` through `mipmap-xxxhdpi`
