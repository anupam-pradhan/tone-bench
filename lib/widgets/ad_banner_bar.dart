import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:spectral_scan_pro/services/ad_service.dart';
import 'package:spectral_scan_pro/services/billing_service.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

/// Non-intrusive banner ad strip that completely disappears when either:
/// 1. User watches 3 rewarded videos today (Same-Day Ad-Free + Pro Pass)
/// 2. User purchases Lifetime Pro Lab (Permanent Ad-Free)
class AdBannerBar extends StatelessWidget {
  const AdBannerBar({
    super.key,
    required this.adService,
    required this.billingService,
    required this.theme,
    required this.onTapRemoveAds,
  });

  final AdService adService;
  final BillingService billingService;
  final StudioThemePreset theme;
  final VoidCallback onTapRemoveAds;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([adService, billingService]),
      builder: (context, _) {
        if (billingService.isPro || adService.isDayPassActive) {
          return const SizedBox.shrink();
        }

        if (adService.bannerLoaded && adService.bannerAd != null) {
          return Container(
            width: double.infinity,
            color: theme.surface,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: adService.bannerAd!.size.width.toDouble(),
                  height: adService.bannerAd!.size.height.toDouble(),
                  child: AdWidget(ad: adService.bannerAd!),
                ),
              ],
            ),
          );
        }

        // Tasteful preview/fallback ad strip showing the 3-video day-pass shortcut
        return InkWell(
          onTap: onTapRemoveAds,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.surfaceElevated,
              border: Border(top: BorderSide(color: theme.border)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: theme.warning.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: theme.warning.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'AD',
                    style: AppThemes.monoStyle.copyWith(
                      color: theme.warning,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Watch ${adService.videosRemaining} video${adService.videosRemaining == 1 ? '' : 's'} → Ad-Free + Pro Today (${adService.videosWatchedToday}/3)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.textSecondary,
                      fontSize: 10.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  'Remove Ads',
                  style: TextStyle(
                    color: theme.primary,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
