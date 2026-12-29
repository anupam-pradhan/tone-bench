import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';
import 'package:spectral_scan_pro/widgets/manual_sheet.dart';

class AboutProSheet extends StatelessWidget {
  const AboutProSheet({
    super.key,
    required this.theme,
    required this.onReplayOnboarding,
  });

  final StudioThemePreset theme;
  final VoidCallback onReplayOnboarding;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.84,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Hero banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.primary.withValues(alpha: 0.22),
                      theme.secondary.withValues(alpha: 0.14),
                    ],
                  ),
                  border: Border.all(color: theme.primary.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: LinearGradient(
                          colors: [theme.primary, theme.secondary],
                        ),
                      ),
                      child: Icon(
                        Icons.workspace_premium_rounded,
                        color: theme.isDark ? const Color(0xFF061014) : Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SpectralScan Pro Lab',
                            style: TextStyle(
                              color: theme.textPrimary,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Zero Ads • No Subscription • 100% Offline',
                            style: TextStyle(
                              color: theme.primary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Transparent Pricing Comparison
              Text(
                'FAIR ONE-TIME GLOBAL PRICING',
                style: TextStyle(
                  color: theme.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.border),
                ),
                child: Column(
                  children: [
                    _priceRow('SpectralScan Pro (Lifetime)', '\$7.99  /  ₹249', theme.success, highlight: true),
                    Divider(color: theme.border, height: 14),
                    _priceRow('SpectralScan Original', '\$9.99 one-time', theme.textSecondary),
                    const SizedBox(height: 6),
                    _priceRow('Decibel X Pro', '\$49.99 / year', theme.danger),
                    const SizedBox(height: 8),
                    Text(
                      'All Pro Lab features are unlocked in this build for full QA testing before connecting Google Play Billing.',
                      style: TextStyle(color: theme.textMuted, fontSize: 10.6, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Data Safety & Privacy Policy (Google Play requirement)
              Text(
                'DATA SAFETY & PRIVACY',
                style: TextStyle(
                  color: theme.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 8),
              _infoTile(
                Icons.shield_rounded,
                'No Audio Recorded or Uploaded',
                'Microphone audio is processed exclusively in RAM for real-time FFT, waterfall, and sweep math. Never sent to any server.',
                theme.success,
              ),
              const SizedBox(height: 8),
              _infoTile(
                Icons.mic_off_rounded,
                'Automatic Background Mic Release',
                'Microphone access stops automatically whenever SpectralScan Pro moves to the background.',
                theme.primary,
              ),
              const SizedBox(height: 8),
              _infoTile(
                Icons.ondemand_video_rounded,
                'Fair Ads + 3-Video Free Day Pass',
                'Free tier shows non-intrusive Google AdMob banners. Watch 3 short videos to remove all ads & unlock Pro Lab for today, or buy once forever via Google Play Billing.',
                theme.secondary,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => ManualSheet(theme: theme),
                        );
                      },
                      icon: const Icon(Icons.menu_book_rounded, size: 16),
                      label: const Text('Manual'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onReplayOnboarding();
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Tour'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: 'SpectralScan Pro',
                        applicationVersion: '1.0.0',
                      ),
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Licenses'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _priceRow(String label, String price, Color color, {bool highlight = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: highlight ? theme.textPrimary : theme.textSecondary,
              fontSize: 12.2,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          price,
          style: AppThemes.monoStyle.copyWith(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _infoTile(IconData icon, String title, String desc, Color color) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 12.4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(
                    color: theme.textSecondary,
                    fontSize: 11.0,
                    height: 1.32,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
