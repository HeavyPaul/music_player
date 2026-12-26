import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'activity.dart';
import 'alarm.dart' show rootNavKey;
import 'config.dart' show kShowTestPanel;
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart';

/// 背景工作（合併、剪影片、存成新歌）做完時，如果 App 還開著，就跳一則提示。
/// 系統通知是原生端另外發的，所以 App 關掉了使用者也會收到。
void bgToast(String message, {String? go}) {
  ActivityLog.instance.add(ActKind.job, message, go: go);
}

/// 背景工作失敗：記一則通知，第二行寫原因（空間不夠、讀不到檔案、格式不支援…）。
Future<void> bgFail(String message, {String? go}) async {
  final List<String> r = await nativeTools.lastError();
  final String code = r[0];
  final String why;
  if (code == 'space') {
    why = trNow('fail_space');
  } else if (code == 'read') {
    why = trNow('fail_read');
  } else if (code == 'format') {
    why = trNow('fail_format');
  } else if (r[1].contains('took too long')) {
    why = trNow('fail_slow');
  } else {
    // 一般使用者只看白話；測試版才多帶原始的錯誤字，方便回報問題。
    why = (r[1].isEmpty || !kShowTestPanel) ? trNow('fail_other') : '${trNow('fail_other')} (${r[1]})';
  }
  ActivityLog.instance.add(ActKind.job, message, go: go, names: <String>[why]);
}

/// 記一則通知（不跳提示）：沒有背景工作可看原因的小失敗。
void noteFail(String message, {String? why}) {
  final ActivityLog log = ActivityLog.instance;
  if (log.events.isNotEmpty && log.events.first.text == message &&
      DateTime.now().millisecondsSinceEpoch - log.events.first.at < 5000) {
    return; // 幾秒內一模一樣的不重複記
  }
  log.add(ActKind.job, message, go: 'fail', names: why == null ? const <String>[] : <String>[why]);
}

/// 只跳一則提示，不記進「活動」的通知（例如「這首歌一開始就播完」這種不是背景工作的訊息）。
void plainToast(String message, {bool keep = false}) {
  if (!keep) return; // 已經有通知記錄了，不再跳提示框（只有重複播放、隨機播放例外）
  final BuildContext? c = rootNavKey.currentContext;
  if (c != null && c.mounted) showToast(c, message, keep: true);
}

/// 工作的種類：做出新歌的在「Clip & Merge」歌單裡看進度，做出新影片的在影片分頁看。
enum BgJobKind { song, video, rec }

/// 一個正在背景進行的工作。
class BgJob {
  BgJob(this.id, this.kind, this.label) : startedAt = DateTime.now();

  /// 給原生端認的代號：原生端用它回報這個工作做到幾 %。
  final String id;
  final BgJobKind kind;

  /// 工作的說明，例如「正在把這一段存成新歌…」。
  final String label;
  final DateTime startedAt;

  /// 0 到 99。-1 代表原生端還沒回報（顯示成「處理中」的流動條）。
  int percent = -1;

  int get elapsedMs => DateTime.now().difference(startedAt).inMilliseconds;
}

/// 現在有哪些背景工作，以及各自做到哪。App 內的進度列都看這裡。
class BgJobs extends ChangeNotifier {
  BgJobs._();

  static final BgJobs instance = BgJobs._();

  final List<BgJob> _jobs = <BgJob>[];
  Timer? _timer;
  bool _polling = false;
  bool _askedNotifications = false;
  int _seq = 0;

  /// 超過這麼久還沒回來的工作，不再顯示（原生端自己最多做 20 分鐘就放棄）。
  static const Duration _giveUp = Duration(minutes: 45);

  List<BgJob> of(BgJobKind kind) =>
      <BgJob>[for (final BgJob j in _jobs) if (j.kind == kind) j];

  bool get any => _jobs.isNotEmpty;

  /// 目前所有背景工作（給「活動」頁顯示）。
  List<BgJob> get all => List<BgJob>.of(_jobs);

  /// 登記一個新工作。把回傳的 [BgJob.id] 交給原生端，做完（或失敗）再呼叫 [finish]。
  BgJob start(BgJobKind kind, String label) {
    _seq++;
    final BgJob j = BgJob('j${DateTime.now().microsecondsSinceEpoch}_$_seq', kind, label);
    _jobs.add(j);
    _timer ??= Timer.periodic(const Duration(seconds: 1), (Timer t) => unawaited(_poll()));
    unawaited(_askNotifications());
    notifyListeners();
    return j;
  }

  /// 進度和「完成」通知在 Android 13 以上要使用者同意。沒用過鬧鐘的人還沒被問過，所以第一次做背景工作時問一次
  /// （每次開 App 最多問一次；不同意也沒關係，App 內的進度列照樣有）。
  Future<void> _askNotifications() async {
    if (_askedNotifications) return;
    _askedNotifications = true;
    try {
      final PermissionStatus s = await Permission.notification.status;
      if (!s.isGranted && !s.isPermanentlyDenied) {
        await Permission.notification.request();
      }
    } catch (_) {
      // 問不到就算了。
    }
  }

  void finish(BgJob j) {
    _jobs.remove(j);
    if (_jobs.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
    notifyListeners();
  }

  Future<void> _poll() async {
    if (_polling) return;
    if (_jobs.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _polling = true;
    try {
      final Map<String, int> now = await nativeTools.jobProgress();
      for (final BgJob j in _jobs) {
        final int? p = now[j.id];
        if (p != null) j.percent = p;
      }
      _jobs.removeWhere((BgJob j) => j.elapsedMs > _giveUp.inMilliseconds);
    } finally {
      _polling = false;
    }
    // 每秒都通知一次：經過的時間也在走。
    if (_jobs.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
    notifyListeners();
  }
}

/// 放在歌單或影片分頁最上面的「處理中」列：一個工作一列，有說明、進度條、百分比和已經過的時間。
class BgJobBanner extends StatelessWidget {
  const BgJobBanner({super.key, required this.kind});

  final BgJobKind kind;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BgJobs.instance,
      builder: (BuildContext context, Widget? child) {
        final List<BgJob> jobs = BgJobs.instance.of(kind);
        if (jobs.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Column(
            children: <Widget>[for (final BgJob j in jobs) _BgJobRow(job: j)],
          ),
        );
      },
    );
  }
}

class _BgJobRow extends StatelessWidget {
  const _BgJobRow({required this.job});

  final BgJob job;

  @override
  Widget build(BuildContext context) {
    final int p = job.percent;
    final int elapsed = job.elapsedMs;
    // 做了幾 % 之後，用「已經花的時間」推算還要多久（一開始跳動太大，所以過 3 秒、3% 才顯示）。
    final String right;
    if (p >= 3 && p < 100 && elapsed >= 3000) {
      final int left = (elapsed * (100 - p) / p).round();
      right = '$p%  ·  ${context.tr('job_left', <String, String>{'t': fmtMs(left)})}';
    } else if (p >= 0) {
      right = '$p%  ·  ${fmtMs(elapsed)}';
    } else {
      right = fmtMs(elapsed);
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.hourglass_top_rounded, size: 16, color: AppColors.violetSoft),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  job.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                right,
                style: const TextStyle(color: AppColors.textMid, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: p >= 0 ? p / 100 : null,
              minHeight: 6,
              backgroundColor: AppColors.line,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.violet),
            ),
          ),
        ],
      ),
    );
  }
}
