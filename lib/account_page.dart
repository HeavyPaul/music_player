// 這個檔案管「帳號」：首頁左上角的頭像，和點頭像進去的「帳號」頁。
// 帳號頁由上到下：Google 帳號（登入／登出）→ 會員狀態（方案、續訂日、管理或取消訂閱）→ 備份與還原。
//
// 會員資格是 Google Play 依「手機上的 Google Play 帳號」認的，跟這裡登入哪個 Google 帳號無關（見 account.dart）。
// 取消訂閱只能在 Google Play 做：這裡的按鈕會直接打開 Google Play 的訂閱管理頁。

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'account.dart';
import 'cat_art.dart';
import 'backup_ui.dart';
import 'billing.dart';
import 'config.dart';
import 'entitlements.dart';
import 'chg_detail_ui.dart' show noteAvatarChanged;
import 'i18n.dart';
import 'native_tools.dart';
import 'settings.dart';
import 'sheets.dart';
import 'theme.dart';
import 'vip_ui.dart';
import 'widgets.dart';
import 'bg_job.dart' show noteFail;

/// Google Play 的訂閱管理頁（可以在這裡取消訂閱）。
const String kPlaySubscriptionsUrl =
    'https://play.google.com/store/account/subscriptions';

void openAccount(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const AccountPage()),
  );
}

/// 頭像沒有照片的時候，顯示名字（沒有名字就用信箱）的第一個字。
String initialsOf(String name, String email) {
  final String t = name.trim().isNotEmpty ? name.trim() : email.trim();
  if (t.isEmpty) return '';
  return String.fromCharCode(t.runes.first).toUpperCase();
}

String _two(int n) => n < 10 ? '0$n' : '$n';

/// 2027/01/23 這種格式（每個語言都看得懂）。
String fmtDate(DateTime d) => '${d.year}/${_two(d.month)}/${_two(d.day)}';

// =====================================================================
// 頭像（首頁左上角、帳號頁上面共用）
// =====================================================================

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, this.size = 40});

  final double size;

  Widget _fallback(double d) {
    final String ini = initialsOf(account.name, account.email);
    return Container(
      width: d,
      height: d,
      alignment: Alignment.center,
      decoration: ini.isEmpty
          ? const BoxDecoration(color: AppColors.surface)
          : const BoxDecoration(gradient: AppColors.accent),
      child: ini.isEmpty
          ? CatAvatar(size: d)
          : Text(
              ini,
              style: TextStyle(
                color: Colors.white,
                fontSize: d * 0.44,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }

  Widget _face(double d) {
    // 自己選的頭像最優先，其次是 Google 的照片，再來是預設的貓咪。
    final String own = settings.avatarPath;
    if (own.isNotEmpty && File(own).existsSync()) {
      return Image.file(
        File(own),
        width: d,
        height: d,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext c, Object e, StackTrace? st) => _fallback(d),
      );
    }
    final String url = account.photoUrl;
    if (url.isEmpty) return _fallback(d);
    return Image.network(
      url,
      width: d,
      height: d,
      fit: BoxFit.cover,
      errorBuilder: (BuildContext c, Object e, StackTrace? st) => _fallback(d),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[account, vip, settings]),
      builder: (BuildContext c, Widget? child) {
        final bool isVip = vip.unlocked;
        const double ring = 2.5;
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(ring),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isVip
                      ? const LinearGradient(
                          colors: <Color>[AppColors.amber, AppColors.orange],
                        )
                      : null,
                  color: isVip ? null : AppColors.glass,
                  border: isVip ? null : Border.all(color: AppColors.line),
                ),
                child: ClipOval(child: _face(size - ring * 2)),
              ),
              if (isVip)
                Positioned(
                  right: -3,
                  bottom: -3,
                  child: Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.base,
                    ),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      color: AppColors.amber,
                      size: size * 0.38,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// =====================================================================
// 帳號頁
// =====================================================================

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  Widget _section(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.violetSoft,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        child: Row(
          children: <Widget>[
            Icon(icon, color: AppColors.textHi, size: 24),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textHi,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textLow,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 換頭像：從手機選一張圖，或換回預設的貓咪。
  Future<void> _changeAvatar(BuildContext context) async {
    final String? v = await showAppSheet<String>(
      context,
      (BuildContext c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.image_rounded, color: AppColors.textHi),
              title: Text(c.tr('avatar_pick'), style: const TextStyle(color: AppColors.textHi)),
              onTap: () => Navigator.of(c).pop('pick'),
            ),
            if (settings.avatarPath.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.pets_rounded, color: AppColors.textHi),
                title: Text(c.tr('avatar_cat'), style: const TextStyle(color: AppColors.textHi)),
                onTap: () => Navigator.of(c).pop('cat'),
              ),
          ],
        ),
      ),
    );
    final String oldAvatar = settings.avatarPath;
    if (v == 'pick') {
      final String path = await nativeTools.pickImage();
      if (path.isNotEmpty) {
        await settings.setAvatarPath(path);
        noteAvatarChanged(oldAvatar, path);
      }
    } else if (v == 'cat') {
      await settings.setAvatarPath('');
      noteAvatarChanged(oldAvatar, '');
    }
  }

  Future<void> _signIn(BuildContext context) async {
    final SignInResult r = await account.signIn();
    if (!context.mounted) return;
    if (r == SignInResult.notConfigured) {
      noteFail(context.tr('acct_not_set_up'));
    } else if (r == SignInResult.failed) {
      noteFail(_withCode(context.tr('acct_sign_in_failed')));
    } else if (r == SignInResult.cancelled) {
      noteFail(_withCode(context.tr('acct_sign_in_cancelled')));
    }
  }

  /// 測試版才在後面加上錯誤代碼（上架版不顯示）。
  String _withCode(String msg) {
    if (!kShowTestPanel || account.lastError.isEmpty) return msg;
    final String e = account.lastError;
    return '$msg\n[${e.length > 120 ? e.substring(0, 120) : e}]';
  }

  Future<void> _manage(BuildContext context) async {
    final bool ok = await nativeTools.openUrl(kPlaySubscriptionsUrl);
    if (!ok && context.mounted) {
      noteFail(context.tr('acct_manage_fail'));
    }
  }

  Widget _profile(BuildContext context) {
    return ListenableBuilder(
      listenable: account,
      builder: (BuildContext c, Widget? child) {
        final bool inNow = account.signedIn;
        final String shown = inNow
            ? (account.name.isNotEmpty ? account.name : account.email)
            : c.tr('acct_guest');
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
          child: Column(
            children: <Widget>[
              GestureDetector(
                onTap: () => unawaited(_changeAvatar(context)),
                child: const AccountAvatar(size: 88),
              ),
              TextButton(
                onPressed: () => unawaited(_changeAvatar(context)),
                child: Text(context.tr('avatar_change')),
              ),
              const SizedBox(height: 14),
              Text(
                shown,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textHi,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                inNow
                    ? (account.name.isNotEmpty ? account.email : '')
                    : c.tr('acct_guest_sub'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textLow,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              if (account.supported) ...<Widget>[
                const SizedBox(height: 14),
                if (account.busy)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                else if (inNow)
                  TextButton(
                    onPressed: () => unawaited(account.signOut()),
                    child: Text(
                      c.tr('acct_sign_out'),
                      style: const TextStyle(
                        color: AppColors.rose,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: GradientButton(
                      label: c.tr('acct_sign_in'),
                      icon: Icons.login_rounded,
                      onTap: () => unawaited(_signIn(c)),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _membership(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[vip, billing]),
      builder: (BuildContext c, Widget? child) {
        final bool isVip = vip.unlocked;
        final bool testOpen = !isVip && !vip.lockOn;
        final DateTime? renews = vip.renewsAt;
        String title = c.tr('vip_name');
        if (isVip && vip.plan == 'monthly') {
          title = '$title · ${c.tr('vip_monthly')}';
        } else if (isVip && vip.plan == 'yearly') {
          title = '$title · ${c.tr('vip_yearly')}';
        } else if (isVip && vip.plan == 'lifetime') {
          title = '$title · ${c.tr('vip_lifetime')}';
        }
        if (!isVip) {
          title = testOpen ? 'Test build: all features unlocked' : c.tr('acct_plan_free');
        }
        if (isVip) {
          final String plan = vip.plan == 'monthly'
              ? c.tr('vip_monthly')
              : vip.plan == 'yearly'
                  ? c.tr('vip_yearly')
                  : vip.plan == 'lifetime'
                      ? c.tr('vip_lifetime')
                      : '';
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.fromLTRB(18, 26, 18, 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF3A2A08), Color(0xFF16110A), Color(0xFF2A1D06)],
              ),
              border: Border.all(color: AppColors.amber, width: 1.4),
              boxShadow: const <BoxShadow>[
                BoxShadow(color: Color(0x55FBBF24), blurRadius: 26, spreadRadius: 1),
              ],
            ),
            child: Column(
              children: <Widget>[
                Container(
                  width: 84,
                  height: 84,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)],
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(color: Color(0x88FBBF24), blurRadius: 22),
                    ],
                  ),
                  child: const Icon(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFF3A2A08),
                    size: 50,
                  ),
                ),
                const SizedBox(height: 16),
                ShaderMask(
                  shaderCallback: (Rect r) => const LinearGradient(
                    colors: <Color>[Color(0xFFFDE68A), Color(0xFFF59E0B)],
                  ).createShader(r),
                  child: Text(
                    c.tr('vip_name').toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.2,
                    ),
                  ),
                ),
                if (plan.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    plan,
                    style: const TextStyle(color: AppColors.textMid, fontSize: 14),
                  ),
                ],
              ],
            ),
          );
        }
        final List<Widget> lines = <Widget>[];
        Widget line(String text, {Color color = AppColors.textMid}) {
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 13.5, height: 1.4),
            ),
          );
        }

        if (isVip && vip.plan == 'lifetime') {
          lines.add(line(c.tr('acct_lifetime_note'), color: AppColors.textHi));
        } else if (isVip) {
          if (renews != null) {
            lines.add(
              line(
                c.tr('acct_renews', <String, String>{'date': fmtDate(renews)}),
                color: AppColors.textHi,
              ),
            );
          }
          lines.add(line(c.tr('acct_renews_note'), color: AppColors.textLow));
        } else if (testOpen) {
          lines.add(
            line(
              'This is a self-installed test build, so there are no free-plan limits. To preview the free or VIP screens, use the Tester section at the bottom of Settings.',
              color: AppColors.textLow,
            ),
          );
        } else {
          for (final String t in c.tr('acct_free_limits2').split('\n')) {
            lines.add(line('•  $t'));
          }
        }

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 18),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          decoration: BoxDecoration(
            color: AppColors.glass,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: isVip ? AppColors.amber : AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.workspace_premium_rounded,
                    color: isVip ? AppColors.amber : AppColors.textLow,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              ...lines,
              const SizedBox(height: 14),
              if (!isVip)
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(
                    label: c.tr('acct_upgrade'),
                    icon: Icons.workspace_premium_rounded,
                    onTap: () => unawaited(showVipSheet(c)),
                  ),
                ),
              if (isVip && kBillingEnabled && vip.plan != 'lifetime')
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(
                    label: c.tr('acct_manage'),
                    icon: Icons.open_in_new_rounded,
                    filled: false,
                    onTap: () => unawaited(_manage(c)),
                  ),
                ),
              if (kBillingEnabled)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () async {
                      await billing.restore();
                      if (c.mounted) showToast(c, c.tr('vip_restored'));
                    },
                    child: Text(
                      c.tr('vip_restore'),
                      style: const TextStyle(color: AppColors.pink),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: AppColors.textHi,
                        size: 20,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Text(
                      context.tr('acct_title'),
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 28),
                  children: <Widget>[
                    _profile(context),
                    _section(context.tr('acct_membership')),
                    _membership(context),
                    _section(context.tr('settings_backup')),
                    _tile(
                      icon: Icons.cloud_upload_outlined,
                      title: context.tr('backup_save'),
                      subtitle: context.tr(
                        kNativeEnabled ? 'backup_save_sub' : 'backup_lite_note',
                      ),
                      onTap: () => unawaited(backupSave(context)),
                    ),
                    _tile(
                      icon: Icons.settings_backup_restore_rounded,
                      title: context.tr('backup_restore'),
                      subtitle: context.tr('backup_restore_sub'),
                      onTap: () => unawaited(backupRestore(context)),
                    ),
                    if (kNativeEnabled && account.supported && account.signedIn) ...<Widget>[
                      _section(context.tr('cloud_section')),
                      _tile(
                        icon: Icons.cloud_upload_rounded,
                        title: context.tr('cloud_save'),
                        subtitle: context.tr('cloud_save_sub'),
                        onTap: () => unawaited(cloudBackupSave(context)),
                      ),
                      _tile(
                        icon: Icons.cloud_download_rounded,
                        title: context.tr('cloud_restore'),
                        subtitle: context.tr('cloud_restore_sub'),
                        onTap: () => unawaited(cloudBackupRestore(context)),
                      ),
                    ],
                    if (kBillingEnabled)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                        child: Text(
                          context.tr('acct_vip_follows'),
                          style: const TextStyle(
                            color: AppColors.textLow,
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
