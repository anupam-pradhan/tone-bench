import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum BillingProblem { storeUnavailable, purchaseFailed, nothingToRestore }

/// One-time lifetime Pro purchase through Google Play Billing.
class BillingService extends ChangeNotifier {
  BillingService({bool startAsPro = false, @visibleForTesting String? reviewerCodeHash})
    : _isPro = startAsPro,
      _reviewerCodeHash = reviewerCodeHash ?? _shippedReviewerCodeHash;

  /// SHA-256 of the random code that lets Google's app reviewers open Pro
  /// without paying. The code itself is never in the app or the repository.
  static const _shippedReviewerCodeHash =
      '158143f4074cff12b73424de40d414c8d023d3da2c9767027cbc3ce1cc34769a';
  final String _reviewerCodeHash;

  /// Must match the in-app product ID in Google Play Console.
  static const String proProductId = 'tonebench_pro_lifetime';
  static const String _entitlementKey = 'tonebench_entitled_v1';

  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  bool _available = false;
  bool _isPro;
  bool _loading = false;
  bool _pending = false;
  bool _disposed = false;
  BillingProblem? _problem;
  ProductDetails? _proProduct;

  bool get isAvailable => _available;
  bool get isPro => _isPro;
  bool get isLoading => _loading;

  /// The payment was started but Google Play has not confirmed it yet.
  bool get isPending => _pending;
  BillingProblem? get problem => _problem;

  /// The local price from Google Play, or null until it is known.
  String? get formattedPrice => _proProduct?.price;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isPro = _isPro || (prefs.getBool(_entitlementKey) ?? false);
      notifyListeners();
      await _connect();
    } catch (_) {
      // No store on this device: the saved entitlement still applies.
    }
  }

  Future<bool> _connect() async {
    final iap = InAppPurchase.instance;
    _available = await iap.isAvailable();
    if (!_available) return false;
    _purchaseSub ??= iap.purchaseStream.listen(
      _onPurchaseUpdated,
      onError: (_) {
        _problem = BillingProblem.purchaseFailed;
        _loading = false;
        notifyListeners();
      },
    );
    if (_proProduct == null) {
      final response = await iap.queryProductDetails({proProductId});
      if (response.productDetails.isNotEmpty) {
        _proProduct = response.productDetails.first;
      }
    }
    notifyListeners();
    return true;
  }

  Future<void> buyPro() async {
    _begin();
    try {
      if (!await _connect() || _proProduct == null) {
        _fail(BillingProblem.storeUnavailable);
        return;
      }
      final started = await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: _proProduct!),
      );
      if (!started) _fail(BillingProblem.purchaseFailed);
    } catch (_) {
      _fail(BillingProblem.purchaseFailed);
    }
  }

  Future<void> restorePurchases() async {
    _begin();
    try {
      if (!await _connect()) {
        _fail(BillingProblem.storeUnavailable);
        return;
      }
      await InAppPurchase.instance.restorePurchases();
      // Restored purchases arrive on the stream just after this call returns.
      await Future<void>.delayed(const Duration(seconds: 2));
      if (_isPro) {
        _loading = false;
        notifyListeners();
      } else {
        _fail(BillingProblem.nothingToRestore);
      }
    } catch (_) {
      _fail(BillingProblem.storeUnavailable);
    }
  }

  /// Opens Pro when [code] is the reviewer code. Spaces, dashes and case do not matter.
  Future<bool> unlockForReview(String code) async {
    final clean = code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (sha256.convert(utf8.encode(clean)).toString() != _reviewerCodeHash) return false;
    await _grantPro();
    notifyListeners();
    return true;
  }

  Future<void> _grantPro() async {
    _isPro = true;
    _problem = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_entitlementKey, true);
  }

  void _begin() {
    _loading = true;
    _problem = null;
    notifyListeners();
  }

  void _fail(BillingProblem problem) {
    _loading = false;
    _problem = problem;
    notifyListeners();
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != proProductId) continue;
      _pending = p.status == PurchaseStatus.pending;
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _grantPro();
        case PurchaseStatus.error:
          _problem = BillingProblem.purchaseFailed;
        case PurchaseStatus.pending:
        case PurchaseStatus.canceled:
          break;
      }
      _loading = false;
      if (p.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(p);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _purchaseSub?.cancel();
    super.dispose();
  }
}
