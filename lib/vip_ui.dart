// 這個檔案管「Soundlight VIP」頁面：說明有哪些功能、月訂閱／年訂閱的按鈕、還原購買。
// 從「設定」打開，或在免費版點到被鎖住的功能時跳出來。

import 'dart:async';

import 'package:flutter/material.dart';

import 'billing.dart';
import 'config.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';

/// 打開 VIP 頁面。[fromLock] 是「點到被鎖住的功能」跳出來的，會先說明「這是進階功能」。
Future<void> showVipSheet(
  BuildContext context, {
  bool fromLock = false,
  String? message,
}) {
  unawaited(billing.refresh());
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (BuildContext sheetContext) {
      return _VipSheet(fromLock: fromLock, parent: context, message: message);
    },
  );
}

class _VipSheet extends StatelessWidget {
  const _VipSheet({
    required this.fromLock,
    required this.parent,
    this.message,
  });

  final bool fromLock;
  final BuildContext parent;

  /// 取代預設的「這是進階功能」說明（例如片段超過 30 秒時用）。
  final String? message;

  Widget _offerButton(BuildContext context, BillingOffer o) {
    final String label = context.tr(
      o.id == kVipYearlyId
          ? 'vip_yearly'
          : (o.id == kVipLifetimeId ? 'vip_lifetime' : 'vip_monthly'),
    );
    final String? regular = o.regular;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.violet,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: billing.busy ? null : () => unawaited(billing.buy(o.id)),
              child: Text(
                '$label   ${o.price}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (regular != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text(
                context.tr('vip_then', <String, String>{'price': regular}),
                style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
        child: ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[billing, vip]),
          builder: (BuildContext c, Widget? _) {
            final List<Widget> kids = <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: AppColors.amber,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      c.tr('vip_name'),
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (fromLock) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  message ?? c.tr('vip_msg'),
                  style: const TextStyle(color: AppColors.textMid, fontSize: 14),
                ),
              ],
              const SizedBox(height: 16),
              for (final String line in c.tr('vip_features2').split('\n'))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.cyan,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          line,
                          style: const TextStyle(
                            color: AppColors.textHi,
                            fontSize: 15,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
            ];

            if (vip.unlocked) {
              kids.add(
                Text(
                  c.tr('vip_active'),
                  style: const TextStyle(
                    color: AppColors.cyan,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
              kids.add(const SizedBox(height: 8));
              kids.add(
                Text(
                  c.tr('vip_renews2'),
                  style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                ),
              );
            } else if (billing.status == BillingStatus.loading) {
              kids.add(
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      c.tr('vip_loading'),
                      style: const TextStyle(color: AppColors.textMid),
                    ),
                  ],
                ),
              );
            } else if (billing.status == BillingStatus.ready) {
              for (final BillingOffer o in billing.offers) {
                kids.add(_offerButton(c, o));
              }
              kids.add(
                Text(
                  c.tr('vip_renews2'),
                  style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                ),
              );
            } else {
              kids.add(
                Text(
                  c.tr('vip_unavailable'),
                  style: const TextStyle(color: AppColors.textMid, fontSize: 14),
                ),
              );
            }

            if (kBillingEnabled) {
              kids.add(const SizedBox(height: 6));
              kids.add(
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () async {
                      await billing.restore();
                      if (parent.mounted) {
                        showToast(parent, parent.tr('vip_restored'));
                      }
                    },
                    child: Text(
                      c.tr('vip_restore'),
                      style: const TextStyle(color: AppColors.pink),
                    ),
                  ),
                ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: kids,
            );
          },
        ),
      ),
    );
  }
}
