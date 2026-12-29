import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Manages Google AdMob Banner + Rewarded Video "Watch 3 Videos = Same-Day
/// Ad-Free + Full Pro Lab Unlock" pass, coordinated with lifetime Play Billing.
class AdService extends ChangeNotifier {
  static const int requiredVideosForDayPass = 3;
  static const String _dateKey = 'spectral_scan_ad_day_key_v1';
  static const String _countKey = 'spectral_scan_ad_videos_today_v1';

  // Official Google AdMob Android TEST unit IDs.
  // Replace with your live AdMob IDs from apps.admob.com before Play Store launch.
  static const String androidBannerAdUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String androidRewardedAdUnitId =
      'ca-app-pub-3940256099942544/5224354917';

  bool _initialized = false;
  int _videosWatchedToday = 0;
  String _trackedDate = '';
  BannerAd? _bannerAd;
  bool _bannerLoaded = false;
  RewardedAd? _rewardedAd;
  bool _loadingRewarded = false;

  int get videosWatchedToday => _videosWatchedToday;
  int get videosRemaining =>
      (requiredVideosForDayPass - _videosWatchedToday).clamp(0, requiredVideosForDayPass);
  bool get isDayPassActive => _videosWatchedToday >= requiredVideosForDayPass;
  bool get bannerLoaded => _bannerLoaded;
  BannerAd? get bannerAd => _bannerAd;
  bool get isRewardedReady => _rewardedAd != null;
  bool get isLoadingRewarded => _loadingRewarded;

  static String _todayString() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  /// Ensures daily counter resets automatically at local midnight.
  void _syncDateIfNeeded() {
    final today = _todayString();
    if (_trackedDate != today) {
      _trackedDate = today;
      _videosWatchedToday = 0;
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await _loadDailyProgress();

    if (kIsWeb || !_isAndroid) return;
    try {
      await MobileAds.instance.initialize();
      _loadBanner();
      _loadRewarded();
    } catch (_) {}
  }

  bool get _isAndroid {
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadDailyProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = _todayString();
      final savedDate = prefs.getString(_dateKey) ?? '';
      if (savedDate == today) {
        _trackedDate = today;
        _videosWatchedToday = prefs.getInt(_countKey) ?? 0;
      } else {
        _trackedDate = today;
        _videosWatchedToday = 0;
        await prefs.setString(_dateKey, today);
        await prefs.setInt(_countKey, 0);
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> recordVideoCompleted() async {
    _syncDateIfNeeded();
    _videosWatchedToday =
        (_videosWatchedToday + 1).clamp(0, requiredVideosForDayPass);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dateKey, _trackedDate);
      await prefs.setInt(_countKey, _videosWatchedToday);
    } catch (_) {}
    if (isDayPassActive) {
      _disposeBanner();
    }
    notifyListeners();
  }

  void _loadBanner() {
    if (isDayPassActive || _bannerAd != null) return;
    final ad = BannerAd(
      adUnitId: androidBannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loaded) {
          _bannerAd = loaded as BannerAd;
          _bannerLoaded = true;
          notifyListeners();
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          _bannerAd = null;
          _bannerLoaded = false;
        },
      ),
    );
    ad.load();
  }

  void _loadRewarded() {
    if (_loadingRewarded || _rewardedAd != null) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: androidRewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          _loadingRewarded = false;
          notifyListeners();
        },
        onAdFailedToLoad: (_) {
          _rewardedAd = null;
          _loadingRewarded = false;
          notifyListeners();
        },
      ),
    );
  }

  /// Shows a real AdMob rewarded video when loaded; returns false if unavailable
  /// so the UI can display an instant simulated preview ad during QA/offline testing.
  Future<bool> showRewardedVideo() async {
    final ad = _rewardedAd;
    if (ad == null) {
      if (!kIsWeb && _isAndroid) _loadRewarded();
      return false;
    }

    final completer = Completer<bool>();
    bool rewarded = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _rewardedAd = null;
        _loadRewarded();
        if (!completer.isCompleted) completer.complete(rewarded);
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _rewardedAd = null;
        _loadRewarded();
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    await ad.show(
      onUserEarnedReward: (_, _) async {
        rewarded = true;
        await recordVideoCompleted();
      },
    );
    return completer.future;
  }

  Future<void> resetDayPassForQa() async {
    _videosWatchedToday = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_countKey, 0);
    } catch (_) {}
    if (!kIsWeb && _isAndroid) _loadBanner();
    notifyListeners();
  }

  void _disposeBanner() {
    _bannerAd?.dispose();
    _bannerAd = null;
    _bannerLoaded = false;
  }

  @override
  void dispose() {
    _disposeBanner();
    _rewardedAd?.dispose();
    super.dispose();
  }
}
