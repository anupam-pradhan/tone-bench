import 'dart:async';
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/services/ad_service.dart';
import 'package:spectral_scan_pro/services/billing_service.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

/// Combined Monetization Sheet:
/// 1. Watch 3 Rewarded Videos -> Same-Day Ad-Free + Full Pro Lab Unlock (resets at midnight)
/// 2. One-Time Lifetime Google Play Purchase -> Remove Ads & Unlock Pro Forever
class AdUnlockSheet extends StatefulWidget {
  const AdUnlockSheet({
    super.key,
    required this.adService,
    required this.billingService,
    required this.theme,
  });

  final AdService adService;
  final BillingService billingService;
  final StudioThemePreset theme;

  @override
  State<AdUnlockSheet> createState() => _AdUnlockSheetState();
}

class _AdUnlockSheetState extends State<AdUnlockSheet> {
  bool _playingPreviewAd = false;

  Future<void> _watchNextVideo() async {
    final shownReal = await widget.adService.showRewardedVideo();
    if (shownReal) return;

    // Preview/offline fallback countdown so the full 3-video day-pass flow is testable anywhere.
    if (!mounted) return;
    setState(() => _playingPreviewAd = true);
    int secs = 3;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          Future.delayed(const Duration(seconds: 1), () {
            if (!ctx.mounted) return;
            if (secs <= 1) {
              Navigator.of(ctx).pop();
            } else {
              setDlgState(() => secs--);
            }
          });
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.play_circle_filled_rounded, size: 22),
                SizedBox(width: 8),
                Text('Rewarded Video (Preview)'),
              ],
            ),
            content: Text('Sponsor preview completes in $secs s…'),
          );
        },
      ),
    );
    await widget.adService.recordVideoCompleted();
    if (mounted) setState(() => _playingPreviewAd = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.adService, widget.billingService]),
      builder: (context, _) {
        final watched = widget.adService.videosWatchedToday;
        final remaining = widget.adService.videosRemaining;
        final dayPass = widget.adService.isDayPassActive;
        final lifePro = widget.billingService.isPro;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                    Icon(Icons.workspace_premium_rounded, color: t.secondary, size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lifePro
                                ? 'Pro Lab Unlocked Forever'
                                : (dayPass ? 'Today\'s Ad-Free Pro Pass Active!' : 'Remove Ads & Unlock Pro'),
                            style: TextStyle(color: t.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            lifePro
                                ? 'Zero ads • All acoustic tools unlocked permanently'
                                : (dayPass
                                    ? 'All ads removed & Pro unlocked until midnight'
                                    : 'Watch 3 short videos for FREE today, or unlock forever'),
                            style: TextStyle(color: t.textSecondary, fontSize: 11.4),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Option 1: Watch 3 Videos = Same-Day Ad-Free + Pro Unlock
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: dayPass ? t.success.withValues(alpha: 0.12) : t.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: dayPass ? t.success : t.primary.withValues(alpha: 0.5),
                      width: 1.4,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            dayPass ? Icons.verified_rounded : Icons.ondemand_video_rounded,
                            color: dayPass ? t.success : t.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              dayPass ? 'Day Pass Active (3/3 Videos Watched)' : 'Free Day Pass · Watch 3 Videos',
                              style: TextStyle(
                                color: t.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '$watched / 3',
                            style: AppThemes.monoStyle.copyWith(
                              color: dayPass ? t.success : t.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // 3-step visual progress pills
                      Row(
                        children: [
                          for (int i = 0; i < 3; i++) ...[
                            Expanded(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                height: 8,
                                decoration: BoxDecoration(
                                  color: i < watched
                                      ? (dayPass ? t.success : t.primary)
                                      : t.border,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                            if (i < 2) const SizedBox(width: 6),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        dayPass
                            ? 'Enjoy 0 ads + full Pro Lab (FRD export, Room Modes, THD, Calibration, 16K FFT) for the rest of today!'
                            : 'Removes ALL ads + unlocks ALL Pro features until midnight today. Watch $remaining more video${remaining == 1 ? '' : 's'}.',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.4, height: 1.35),
                      ),
                      if (!dayPass && !lifePro) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _playingPreviewAd ? null : _watchNextVideo,
                            icon: const Icon(Icons.play_arrow_rounded, size: 19),
                            label: Text(
                              'Watch Video (${watched + 1}/3) · Free Unlock',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: t.primary,
                              foregroundColor: t.isDark ? const Color(0xFF061014) : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Option 2: Lifetime One-Time Purchase
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: t.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: t.secondary.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.bolt_rounded, color: t.secondary, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Lifetime Pro Lab (No Subscription)',
                              style: TextStyle(color: t.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            widget.billingService.formattedPrice,
                            style: AppThemes.monoStyle.copyWith(
                              color: t.secondary,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'One-time payment via Google Play (regional PPP pricing, e.g. ₹249 India / \$7.99 US). Remove ads forever & keep all future Pro updates.',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.2, height: 1.35),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: lifePro ? null : widget.billingService.buyPro,
                              style: FilledButton.styleFrom(
                                backgroundColor: t.secondary,
                                foregroundColor: const Color(0xFF140D04),
                              ),
                              child: Text(
                                lifePro ? 'Owned Forever' : 'Buy Once · Remove Ads',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.2),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: widget.billingService.restorePurchases,
                            child: const Text('Restore', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      if (widget.billingService.lastError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            widget.billingService.lastError!,
                            style: TextStyle(color: t.warning, fontSize: 10.5),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),
                // QA preview switcher so developers can test Ad Banner / 0-3 videos / Lifetime Pro
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () {
                        widget.adService.resetDayPassForQa();
                        if (lifePro) widget.billingService.togglePreviewTier();
                      },
                      child: Text(
                        'Preview Ad Mode',
                        style: TextStyle(color: t.textMuted, fontSize: 10.5),
                      ),
                    ),
                    Text('·', style: TextStyle(color: t.textMuted)),
                    TextButton(
                      onPressed: widget.billingService.togglePreviewTier,
                      child: Text(
                        lifePro ? 'Switch to Free QA' : 'Unlock Pro QA',
                        style: TextStyle(color: t.textMuted, fontSize: 10.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
