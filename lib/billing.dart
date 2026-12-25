// 這個檔案管「VIP 訂閱」：向 Google Play 查價格、購買、還原購買，
// 再告訴 vip（entitlements.dart）「這個人現在有沒有訂閱」。
// 用的是 Flutter 官方的 in_app_purchase 套件。Google Play 自己記得是誰買的（跟 Google 帳號綁在一起），
// 所以換手機、重新安裝之後按「還原購買」就會回來，不需要另外登入。
//
// 重要：只有「從 Google Play 安裝」（內部測試也算）的 App 才查得到商品。
// 用 GitHub 做出來直接安裝的 APK 會顯示「這個安裝版本無法購買」，這是正常的。
// 這裡每個動作都包了 try/catch：Google Play 不能用的時候，只會顯示「無法購買」，不會當機。
//
// 精簡版（lite）會把這個檔案換成一個什麼都不做的替身（make_lite.py），而且不安裝購買外掛。

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'config.dart';
import 'entitlements.dart';

/// 在 Google Play 後台建立的三個商品的代號（Product ID）。要跟後台一模一樣。
/// 月、年是「訂閱」；永久（lifetime）是「一次買斷」的商品。
const String kVipMonthlyId = 'soundlight_vip_monthly';
const String kVipYearlyId = 'soundlight_vip_yearly';
const String kVipLifetimeId = 'soundlight_vip_lifetime';
const Set<String> kVipProductIds = <String>{kVipMonthlyId, kVipYearlyId, kVipLifetimeId};

enum BillingStatus {
  /// 這個版本沒有購買功能，或還沒開始問 Google Play。
  off,

  /// 正在問 Google Play。
  loading,

  /// 查到商品了，可以購買。
  ready,

  /// 沒有 Google Play、沒有查到商品（不是從 Google Play 安裝的），或出了問題。
  unavailable,
}

/// 畫面上要顯示的一個訂閱方案。
class BillingOffer {
  const BillingOffer({required this.id, required this.price, this.regular});

  /// 商品代號（kVipMonthlyId、kVipYearlyId 或 kVipLifetimeId）。
  final String id;

  /// Google Play 給的價格文字（已經是當地貨幣，例如 $2.99）。有「首月優惠」的時候，這是優惠價。
  final String price;

  /// 有優惠的時候，優惠結束後的原價文字；沒有優惠就是 null。
  final String? regular;
}

class BillingController extends ChangeNotifier {
  BillingStatus status = BillingStatus.off;

  /// 查到的方案：月、年、永久，照這個順序。
  List<BillingOffer> offers = <BillingOffer>[];

  /// 正在跟 Google Play 購買中（用來把按鈕暫時關掉）。
  bool busy = false;

  bool _started = false;
  bool _available = false;
  final Map<String, ProductDetails> _details = <String, ProductDetails>{};
  StreamSubscription<List<PurchaseDetails>>? _sub;

  InAppPurchase get _iap => InAppPurchase.instance;

  /// 啟動：問 Google Play 有沒有商品、有沒有已經買過的訂閱。不會丟出錯誤。
  Future<void> init() async {
    if (_started || !kBillingEnabled) return;
    _started = true;
    status = BillingStatus.loading;
    notifyListeners();
    try {
      final bool available = await _iap.isAvailable();
      _available = available;
      if (!available) {
        status = BillingStatus.unavailable;
        notifyListeners();
        return;
      }
      _sub ??= _iap.purchaseStream.listen(
        (List<PurchaseDetails> list) => unawaited(_onPurchases(list)),
        onError: (Object _) {
          busy = false;
          notifyListeners();
        },
      );
      try {
        await _loadProducts();
      } catch (_) {
        // 查不到價格也沒關係，下面還是要確認「已經買過的訂閱」。
        status = BillingStatus.unavailable;
        notifyListeners();
      }
      // 重新確認有沒有有效的訂閱（換新手機、重新安裝之後也靠這一步找回來）。
      await _iap.restorePurchases();
    } catch (_) {
      if (status == BillingStatus.loading) {
        status = BillingStatus.unavailable;
      }
      busy = false;
      notifyListeners();
    }
  }

  /// 打開 VIP 頁面的時候呼叫：上次失敗的話，再試一次。
  Future<void> refresh() async {
    if (status == BillingStatus.unavailable) {
      _started = false;
    }
    await init();
  }

  Future<void> _loadProducts() async {
    final ProductDetailsResponse r =
        await _iap.queryProductDetails(kVipProductIds);
    _details.clear();
    final Map<String, ProductDetails> top = <String, ProductDetails>{};
    for (final ProductDetails d in r.productDetails) {
      final ProductDetails? have = _details[d.id];
      // 同一個商品可能有好幾個方案（例如「首月優惠」）：選最便宜的，也就是這個人現在買得到的價格。
      if (have == null || d.rawPrice < have.rawPrice) {
        _details[d.id] = d;
      }
      final ProductDetails? high = top[d.id];
      if (high == null || d.rawPrice > high.rawPrice) {
        top[d.id] = d;
      }
    }
    final List<BillingOffer> list = <BillingOffer>[];
    for (final String id in <String>[kVipMonthlyId, kVipYearlyId, kVipLifetimeId]) {
      final ProductDetails? d = _details[id];
      if (d == null) continue;
      // 有優惠的時候，同時告訴使用者「優惠結束後」的價格（Google Play 規定要寫清楚）。
      final ProductDetails? high = top[id];
      list.add(
        BillingOffer(
          id: id,
          price: d.price,
          regular: (high != null && high.rawPrice > d.rawPrice) ? high.price : null,
        ),
      );
    }
    offers = list;
    status = list.isEmpty ? BillingStatus.unavailable : BillingStatus.ready;
    notifyListeners();
  }

  /// 開始購買。Google Play 會自己跳出付款視窗。
  Future<void> buy(String productId) async {
    final ProductDetails? d = _details[productId];
    if (busy || status != BillingStatus.ready || d == null) return;
    busy = true;
    notifyListeners();
    try {
      final bool started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: d),
      );
      if (!started) busy = false;
    } catch (_) {
      busy = false;
    }
    notifyListeners();
  }

  /// 還原購買：重新向 Google Play 確認這個帳號有沒有有效的訂閱。
  Future<void> restore() async {
    if (!kBillingEnabled) return;
    try {
      if (status == BillingStatus.off || status == BillingStatus.unavailable) {
        await refresh();
      }
      if (_available) await _iap.restorePurchases();
    } catch (_) {
      // 查不到就當作沒有。
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    bool active = false;
    // 有好幾筆的時候，取購買時間最新的那一筆（只用來在「帳號」頁顯示方案和續訂日）。
    String plan = '';
    int since = 0;
    bool lifetime = false;
    for (final PurchaseDetails p in list) {
      if (!kVipProductIds.contains(p.productID)) continue;
      if (p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored) {
        active = true;
        if (p.productID == kVipLifetimeId) lifetime = true;
        final int t = int.tryParse(p.transactionDate ?? '') ?? 0;
        if (t >= since) {
          since = t;
          plan = p.productID == kVipYearlyId ? 'yearly' : 'monthly';
        }
      }
      // 訂閱一定要「確認收到」，不然 Google 三天後會自動退款。
      if (p.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(p);
        } catch (_) {
          // 下次啟動時還會再收到一次，到時候再確認。
        }
      }
    }
    // 有買永久的話，永遠以「永久」為準（不管同時有沒有訂閱）。
    if (lifetime) plan = 'lifetime';
    if (active) vip.confirmPaid(plan: plan, sinceMs: since);
    busy = false;
    notifyListeners();
  }
}

/// 整個 App 共用一個。
final BillingController billing = BillingController();
