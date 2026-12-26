// 這個檔案管「Google 帳號」：登入、登出，還有在畫面上顯示的名字、信箱、頭像。
// 只有這個檔案會用到 google_sign_in 外掛；精簡版（lite）會把它換成一個什麼都不做的替身（make_lite.py）。
//
// 重要：登入只是「顯示你是誰」。VIP 會員是 Google Play 依「手機上的 Google Play 帳號」認的，
// 跟這裡登入哪一個帳號沒有關係；換手機之後按「還原購買」就會回來。
// 名字、信箱、頭像網址只存在這支手機裡，不會傳到我們的伺服器（我們沒有伺服器）。
//
// 還沒設定 kGoogleWebClientId（config.dart）的時候，登入按鈕只會顯示「尚未設定」，不會當機。
// 這裡每個動作都包了 try/catch：登入失敗只是顯示提醒，不會影響播放。

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'acct_stats.dart';
import 'config.dart';

/// 按下「用 Google 登入」之後的結果。
enum SignInResult {
  /// 登入成功。
  ok,

  /// 使用者按了返回或取消。
  cancelled,

  /// 這個版本還沒有設定 Google 登入（kGoogleWebClientId 是空的）。
  notConfigured,

  /// 其他失敗（沒網路、Google 帳號設定不對…）。
  failed,
}

class AccountController extends ChangeNotifier {
  /// 目前登入的 Google 帳號資料；沒登入就是空字串。
  String name = '';
  String email = '';
  String photoUrl = '';

  /// 正在登入中（用來把按鈕暫時關掉）。
  bool busy = false;

  /// 最近一次登入失敗的原因代碼（只在測試版顯示給開發者看）。
  String lastError = '';

  Future<void>? _init;

  /// 這個版本有沒有登入功能（精簡版的替身是 false）。
  bool get supported => true;

  /// 有沒有設定 Google 登入用的 ID。
  bool get configured => kGoogleWebClientId.isNotEmpty;

  bool get signedIn => email.isNotEmpty;

  /// 讀回上次登入的資料（讓頭像一打開 App 就出現，不用等網路）。不會丟出錯誤。
  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      email = p.getString('acct_email') ?? '';
      name = p.getString('acct_name') ?? '';
      photoUrl = p.getString('acct_photo') ?? '';
    } catch (_) {
      // 讀不到就當作沒登入。
    }
    await acctStats.load(signedIn);
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('acct_email', email);
      await p.setString('acct_name', name);
      await p.setString('acct_photo', photoUrl);
    } catch (_) {
      // 存不到就算了，下次再登入一次。
    }
  }

  /// 外掛一定要先 initialize 一次才能用（而且只能一次）。失敗的話下次可以再試。
  Future<void> _ensureInit() async {
    final Future<void> f =
        _init ??= GoogleSignIn.instance.initialize(serverClientId: kGoogleWebClientId);
    try {
      await f;
    } catch (_) {
      _init = null;
      rethrow;
    }
  }

  /// 用 Google 登入。不會丟出錯誤，結果用 [SignInResult] 回報。
  Future<SignInResult> signIn() async {
    if (!configured) return SignInResult.notConfigured;
    if (busy) return SignInResult.failed;
    busy = true;
    notifyListeners();
    try {
      await _ensureInit();
      final GoogleSignInAccount a = await GoogleSignIn.instance.authenticate();
      name = a.displayName ?? '';
      email = a.email;
      photoUrl = a.photoUrl ?? '';
      await _save();
      unawaited(acctStats.onSignIn());
      return SignInResult.ok;
    } catch (e) {
      lastError = '$e';
      // 使用者自己按返回，不算錯誤。
      if ('$e'.toLowerCase().contains('cancel')) return SignInResult.cancelled;
      return SignInResult.failed;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// 測試版專用：假裝已登入／登出（只存在這次執行，重開就沒了），用來預覽登入後的畫面。
  void simulate(bool on) {
    if (!kShowTestPanel) return;
    name = on ? 'Test user' : '';
    email = on ? 'test@example.com' : '';
    photoUrl = '';
    notifyListeners();
  }

  /// 取得「讀寫 App 自己的雲端備份資料夾」的通行證（只能碰這個 App 自己的資料夾，碰不到你其他的雲端硬碟檔案）。
  /// 沒登入、沒網路或使用者不同意就回 null，不會丟出錯誤。
  Future<String?> driveToken() async {
    if (!configured || !signedIn) return null;
    const List<String> scopes = <String>['https://www.googleapis.com/auth/drive.appdata'];
    try {
      await _ensureInit();
      final GoogleSignInAuthorizationClient c = GoogleSignIn.instance.authorizationClient;
      GoogleSignInClientAuthorization? a = await c.authorizationForScopes(scopes);
      a ??= await c.authorizeScopes(scopes);
      return a.accessToken;
    } catch (_) {
      return null;
    }
  }

  /// 登出：先清掉畫面上的資料，再通知 Google（通知失敗也沒關係）。
  Future<void> signOut() async {
    final bool was = signedIn;
    name = '';
    email = '';
    photoUrl = '';
    notifyListeners();
    await _save();
    if (was) unawaited(acctStats.onSignOut());
    if (!configured) return;
    try {
      await _ensureInit();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // 本機的資料已經清掉了。
    }
  }
}

/// 整個 App 共用一個。
final AccountController account = AccountController();
