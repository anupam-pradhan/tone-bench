import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class ManualSheet extends StatelessWidget {
  const ManualSheet({super.key, required this.theme});
  final StudioThemePreset theme;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.84),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: t.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.menu_book_rounded, color: t.primary, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Studio Manual & Quick Guide',
                    style: TextStyle(color: t.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _entry(t, Icons.show_chart_rounded, 'Live RTA & Split Waterfall',
                  'Shows real-time FFT spectrum (20 Hz–20 kHz) with Fast & Slow averaged curves. Switch between Line, ISO 31-band 1/3-Octave Bars, or Both. Tap Split to view RTA + Waterfall simultaneously. Freeze keeps the last spectrum on screen for Cursor inspection and export.'),
              _entry(t, Icons.ssid_chart_rounded, 'Oscilloscope (Scope)',
                  'Displays time-domain waveforms with rising-edge trigger lock. Adjust timebase (5–40 ms) and vertical gain (1x–8x) to inspect pure sine tones, clipping, or transient shape.'),
              _entry(t, Icons.graphic_eq_rounded, 'Sine Sweep & Room Health',
                  'Plays a calibrated Farina log sine sweep through Left, Right, or Both speakers and deconvolves the room response. View Flatness, Low -3 dB extension, and worst bass room mode. Use Auto-PEQ in Lab to generate Equalizer APO / MiniDSP / WiiM filters.'),
              _entry(t, Icons.timeline_rounded, 'Impulse Response (IR)',
                  'Visualizes direct sound and reflections in ETC (dB) with the Schroeder Energy Decay Curve (EDC) overlaid, or raw Linear amplitude. Automatically pins the strongest early reflection with distance in meters.'),
              _entry(t, Icons.speed_rounded, 'SPL / LAeq Meter & Pitch Tuner',
                  'Switch A/C/Z weighting in Settings. Use Calibration Wizard to match a reference SPL meter. Monitor 60-second exposure history against the WHO 85 dBA line, or tap Match Tone on any detected peak to test/mask frequencies.'),
              _entry(t, Icons.science_rounded, 'Acoustics Lab (5 Pro Tools)',
                  '• Room Modes: Axial/tangential/oblique standing waves + 38% rule + RTA overlay.\n• Auto-PEQ: Ready-to-copy Equalizer APO correction cuts.\n• THD & SINAD: Real-time H2–H6 harmonic distortion.\n• 1/3-Oct Table: 31 ISO numeric dB readouts.\n• Noise Log & WAV Analyzer: Long-term CSV logging + offline WAV FFT import.'),
              _entry(t, Icons.campaign_rounded, 'Generator & Tinnitus Relief',
                  'Generate Pink, White, or Brown noise, 4 tone waveforms, Speaker Polarity Pulse (check woofer wiring!), or Notched Relief Noise (RBJ biquad band-stop centered on your tinnitus pitch).'),
              _entry(t, Icons.ondemand_video_rounded, 'Free Day Pass & Lifetime Pro',
                  'Watch 3 short videos to remove ALL ads and unlock ALL Pro Lab tools for the rest of today — resets automatically at midnight. Or unlock Lifetime Pro once via Google Play Billing with no subscription.'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entry(StudioThemePreset t, IconData icon, String title, String body) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surfaceElevated,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: t.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: t.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: t.textPrimary, fontSize: 12.8, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(body, style: TextStyle(color: t.textSecondary, fontSize: 11.2, height: 1.38)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
