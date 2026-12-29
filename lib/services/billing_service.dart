import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Production Google Play Billing service for one-time lifetime Pro Lab unlock.
/// Product ID must match Google Play Console -> Monetize -> In-app products.
class BillingService extends ChangeNotifier {
  static const String proProductId = 'spectralscan_pro_lifetime';
  static const String _entitlementKey = 'spectral_scan_pro_entitled_v1';

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  bool _available = false;
  bool _isPro = false; // Real Play Store default: Free tier shows banner ad + 3-video day pass
  bool _loading = false;
  String? _lastError;
  ProductDetails? _proProduct;

  bool get isAvailable => _available;
  bool get isPro => _isPro;
  bool get isLoading => _loading;
  String? get lastError => _lastError;
  ProductDetails? get proProduct => _proProduct;
  String get formattedPrice => _proProduct?.price ?? '\$7.99';

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_entitlementKey);
      if (saved != null) _isPro = saved;

      _available = await _iap.isAvailable();
      if (!_available) return;

      _purchaseSub?.cancel();
      _purchaseSub = _iap.purchaseStream.listen(
        _onPurchaseUpdated,
        onError: (e) {
          _lastError = e.toString();
          _loading = false;
          notifyListeners();
        },
      );

      final response = await _iap.queryProductDetails({proProductId});
      if (response.productDetails.isNotEmpty) {
        _proProduct = response.productDetails.first;
      }
      notifyListeners();
    } catch (_) {
      // Gracefully keep local state on headless/unsupported platforms.
    }
  }

  Future<void> buyPro() async {
    if (!_available || _proProduct == null) {
      _lastError = 'Google Play Store unavailable in this preview.';
      notifyListeners();
      return;
    }
    _loading = true;
    _lastError = null;
    notifyListeners();
    final param = PurchaseParam(productDetails: _proProduct!);
    await _iap.buyNonConsumable(purchaseParam: param);
  }

  Future<void> restorePurchases() async {
    if (!_available) {
      _lastError = 'Google Play Store unavailable in this preview.';
      notifyListeners();
      return;
    }
    _loading = true;
    _lastError = null;
    notifyListeners();
    await _iap.restorePurchases();
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != proProductId) continue;
      if (p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored) {
        _isPro = true;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_entitlementKey, true);
        _loading = false;
      } else if (p.status == PurchaseStatus.error) {
        _lastError = p.error?.message ?? 'Purchase failed';
        _loading = false;
      } else if (p.status == PurchaseStatus.canceled) {
        _loading = false;
      }
      if (p.pendingCompletePurchase) {
        await _iap.completePurchase(p);
      }
    }
    notifyListeners();
  }

  /// QA helper to preview Free vs Pro mode inside the app without spending money.
  Future<void> togglePreviewTier() async {
    _isPro = !_isPro;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_entitlementKey, _isPro);
    } catch (_) {}
    notifyListeners();
  }

  @override
  void dispose() {
    _purchaseSub?.cancel();
    super.dispose();
  }
}
