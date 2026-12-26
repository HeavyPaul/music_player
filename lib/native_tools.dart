// 這個檔案是「原生功能」的橋：等化器／重低音、刪除歌曲（最近刪除）、分享歌曲。
// 原生那一半是 tools/android_native/ToolsChannel.java.tmpl，打包時會自動放進去。
//
// 這裡的每個函式都不會丟出錯誤：不能用的時候會回傳「不能用」的結果，畫面再決定怎麼顯示。

import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'config.dart';

const MethodChannel _channel = MethodChannel('soundlight/tools');

/// 系統對話框（移到垃圾桶、還原、永久刪除）的結果。
enum MediaOutcome {
  /// 使用者按了「允許」，已經完成。
  ok,

  /// 使用者按了「不允許」，什麼都沒變。
  cancel,

  /// 這支手機的 Android 版本太舊（要 Android 11 以上）。
  unsupported,

  /// 其他錯誤，什麼都沒變。
  error,
}

/// 原生等化器的狀態。
class NativeEq {
  const NativeEq({
    required this.ok,
    this.reason = '',
    this.via = '',
    this.freqsHz = const <int>[],
    this.minMb = -1500,
    this.maxMb = 1500,
    this.bassSupported = false,
  });

  /// 等化器已經接上正在播放的聲音。
  final bool ok;

  /// 不能用的原因代碼（給畫面和除錯用）。
  final String reason;

  /// 播放的 audio session 是從哪裡找到的：dart（播放器告訴我們）或 native（原生自己找）。
  final String via;

  /// 每一段頻率的中心點（Hz）。
  final List<int> freqsHz;

  /// 每一段可以調的範圍（毫貝，1 dB ＝ 100 毫貝）。
  final int minMb;
  final int maxMb;

  /// 這支手機有沒有重低音。
  final bool bassSupported;

  static const NativeEq unavailable = NativeEq(ok: false, reason: 'off');
}

/// 檔案選擇器（存備份檔、讀備份檔）的結果。
enum FileStatus {
  /// 完成了。
  ok,

  /// 使用者按了返回或取消。
  cancel,

  /// 出了問題（原因在 [FileReply.why]）。
  error,
}

class FileReply {
  const FileReply(this.status, {this.text = '', this.why = ''});

  final FileStatus status;

  /// 讀檔的時候，檔案裡的文字。
  final String text;

  /// 出問題的原因代碼（給除錯用）。
  final String why;
}

FileReply _parseFile(Object? raw) {
  if (raw is Map) {
    final String s = _asStr(raw['status']);
    if (s == 'ok') return FileReply(FileStatus.ok, text: _asStr(raw['text']));
    if (s == 'cancel') return const FileReply(FileStatus.cancel);
    return FileReply(FileStatus.error, why: _asStr(raw['why']));
  }
  if (raw == 'cancel') return const FileReply(FileStatus.cancel);
  return const FileReply(FileStatus.error, why: 'bad_reply');
}

int _asInt(Object? v, int def) => v is num ? v.toInt() : def;

String _asStr(Object? v) => v is String ? v : '';

NativeEq _parseEq(Object? raw) {
  if (raw is! Map) return const NativeEq(ok: false, reason: 'bad_reply');
  final List<int> freqs = <int>[];
  final Object? f = raw['freqs'];
  if (f is List) {
    for (final Object? e in f) {
      if (e is num) freqs.add(e.toInt());
    }
  }
  final bool ok = raw['ok'] == true && freqs.isNotEmpty;
  return NativeEq(
    ok: ok,
    reason: ok ? '' : (_asStr(raw['reason']).isEmpty ? 'no_bands' : _asStr(raw['reason'])),
    via: _asStr(raw['via']),
    freqsHz: freqs,
    minMb: _asInt(raw['minMb'], -1500),
    maxMb: _asInt(raw['maxMb'], 1500),
    bassSupported: raw['bassSupported'] == true,
  );
}

MediaOutcome _parseOutcome(Object? raw) {
  switch (raw) {
    case 'ok':
      return MediaOutcome.ok;
    case 'cancel':
      return MediaOutcome.cancel;
    case 'unsupported':
      return MediaOutcome.unsupported;
    default:
      return MediaOutcome.error;
  }
}

/// 一個錄好的檔案。
/// 錄音垃圾桶裡的一筆。
class RecTrashEntry {
  const RecTrashEntry({required this.name, required this.path, required this.at});

  final String name;
  final String path;
  final int at;
}

class RecordingFile {
  const RecordingFile({
    required this.name,
    required this.path,
    required this.size,
    required this.modified,
  });

  final String name;
  final String path;
  final int size;
  final int modified;
}

class NativeTools {
  const NativeTools();

  /// 把等化器接上播放中的聲音，並問它有幾段、範圍多大。不會改任何設定。
  /// [sessionId] 是播放器告訴我們的 audio session（不知道就給 0，原生會自己找）。
  Future<NativeEq> eqBind(int sessionId) async {
    if (!kNativeEnabled) return NativeEq.unavailable;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'eqBind',
        <String, Object?>{'sessionId': sessionId},
      );
      return _parseEq(raw);
    } catch (_) {
      return NativeEq(ok: false, reason: 'channel_error');
    }
  }

  /// 套用設定。[levelsMb] 是每一段的增益（毫貝），[bass] 是重低音強度 0–1000。
  Future<NativeEq> eqApply({
    required int sessionId,
    required bool enabled,
    required List<int> levelsMb,
    required int bass,
  }) async {
    if (!kNativeEnabled) return NativeEq.unavailable;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'eqApply',
        <String, Object?>{
          'sessionId': sessionId,
          'enabled': enabled,
          'levels': levelsMb,
          'bass': bass,
        },
      );
      return _parseEq(raw);
    } catch (_) {
      return NativeEq(ok: false, reason: 'channel_error');
    }
  }

  /// 開啟「分享」選單，把這首歌傳給別的 App。回傳有沒有成功開啟。
  Future<bool> share(int songId, String title) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'share',
        <String, Object?>{'id': songId, 'title': title},
      );
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 用手機的瀏覽器（或 Google Play）打開一個網址，例如 Google Play 的訂閱管理頁。回傳有沒有成功打開。
  Future<bool> openUrl(String url) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'openUrl',
        <String, Object?>{'url': url},
      );
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 開啟系統的「儲存檔案」視窗，讓使用者選地方（手機、Google 雲端硬碟…），把文字存成檔案。
  Future<FileReply> saveTextFile(String name, String text) async {
    if (!kNativeEnabled) return const FileReply(FileStatus.error, why: 'no_native');
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'saveFile',
        <String, Object?>{'name': name, 'text': text},
      );
      return _parseFile(raw);
    } catch (_) {
      return const FileReply(FileStatus.error, why: 'channel_error');
    }
  }

  /// 開啟系統的「選擇檔案」視窗，讀出使用者選的檔案裡的文字。
  Future<FileReply> openTextFile() async {
    if (!kNativeEnabled) return const FileReply(FileStatus.error, why: 'no_native');
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('openFile');
      return _parseFile(raw);
    } catch (_) {
      return const FileReply(FileStatus.error, why: 'channel_error');
    }
  }

  /// 移到系統垃圾桶（Android 11 以上；系統會跳出一個確認視窗）。
  // ---------------------------------------------------------------
  // 鬧鐘
  // ---------------------------------------------------------------

  /// 把全部鬧鐘交給原生排程。回傳 'exact'（準時）、'inexact'（沒有精準鬧鐘權限，可能晚一點）、
  /// 'unsupported'（這個版本沒有原生功能）或 'error'。
  Future<String> alarmSync(
    List<Map<String, Object?>> items,
    String title,
    String text,
    String stopLabel,
    String snoozeLabel,
    String nextTitle,
    String missedTitle,
    bool countdown,
    int snoozeMin,
  ) async {
    if (!kNativeEnabled) return 'unsupported';
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'alarmSync',
        <String, Object?>{
          'items': items,
          'title': title,
          'text': text,
          'stopLabel': stopLabel,
          'snoozeLabel': snoozeLabel,
          'nextTitle': nextTitle,
          'missedTitle': missedTitle,
          'countdown': countdown,
          'snoozeMin': snoozeMin,
        },
      );
      return raw is String ? raw : 'error';
    } catch (_) {
      return 'error';
    }
  }

  /// 測試鬧鐘：[seconds] 秒後，走和真的鬧鐘一樣的路徑響一次（不會動到清單）。
  Future<bool> alarmTest(Map<String, Object?> item, int seconds) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'alarmTest',
        <String, Object?>{'item': item, 'seconds': seconds},
      );
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 倒數計時：[seconds] 秒後由原生鬧鐘響（手機鎖著、App 關掉也會響）。回傳「幾點響」（毫秒），排不出來回傳 0。
  Future<int> timerStart(
    int seconds,
    String title,
    String text, {
    String? tune,
    List<Object> songs = const <Object>[],
  }) async {
    if (!kNativeEnabled) return 0;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'timerStart',
        <String, Object?>{
          'seconds': seconds,
          'title': title,
          'text': text,
          'tune': tune,
          'songs': songs,
        },
      );
      return raw is num ? raw.toInt() : 0;
    } catch (_) {
      return 0;
    }
  }

  /// 取消還在等的倒數。
  Future<void> timerCancel() async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('timerCancel');
    } catch (_) {
      // 取消不了就算了。
    }
  }

  /// 還在等的倒數：[幾點響（毫秒，沒有就是 0）, 設定幾秒]。
  Future<List<int>> timerState() async {
    if (!kNativeEnabled) return <int>[0, 0];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('timerState');
      if (raw is Map) {
        final Object? e = raw['end'];
        final Object? t = raw['total'];
        return <int>[e is num ? e.toInt() : 0, t is num ? t.toInt() : 0];
      }
    } catch (_) {
      // 問不到就當作沒有倒數。
    }
    return <int>[0, 0];
  }

  /// 這支手機上有哪些設定會讓鬧鐘不準：notif（通知）、full（全螢幕）、battery（電池）、vol／volMax（鬧鐘音量）、maker（廠牌）。
  /// 問不到的項目不會出現在結果裡。
  Future<Map<String, Object?>> alarmHealth() async {
    if (!kNativeEnabled) return <String, Object?>{};
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('alarmHealth');
      if (raw is Map) {
        final Map<String, Object?> out = <String, Object?>{};
        raw.forEach((dynamic k, dynamic v) {
          if (k is String) out[k] = v;
        });
        return out;
      }
    } catch (_) {
      // 問不到就當作沒有資訊。
    }
    return <String, Object?>{};
  }

  /// 打開系統設定裡能修好這一項的頁面：'notif'、'full'、'battery'、'sound'（其他就是這個 App 的設定頁）。
  Future<bool> openSystemPage(String kind) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('openSettings', <String, Object?>{'kind': kind});
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 這個鬧鐘現在有沒有一個還沒響的貪睡（在通知上按貪睡也算）。
  Future<bool> snoozePending(int id) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('snoozePending', <String, Object?>{'id': id});
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 已經響過、用完的「只響一次」鬧鐘編號（App 沒開著的時候響的也算）。[except] 是正在響的那個。
  Future<List<int>> takeOnceOff({int except = -1}) async {
    if (!kNativeEnabled) return <int>[];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('takeOnceOff', <String, Object?>{'except': except});
      if (raw is List) {
        return <int>[for (final Object? e in raw) if (e is num) e.toInt()];
      }
    } catch (_) {
      // 問不到就算了。
    }
    return <int>[];
  }

  /// 通知欄的計時小卡（手機自己讓數字一秒一秒跳，App 關掉也會跳）。
  /// [slot]：0 = 睡眠定時、1 = 倒數、2 = 碼表。[down] = true 是倒數到 [endMs]（幾點，毫秒），時間到通知自己消失；
  /// false 是從 [elapsedMs] 往上數，[running] = false 就停在那個數字（碼表暫停）。
  Future<void> liveNote(
    int slot,
    String title,
    String text, {
    bool down = true,
    int endMs = 0,
    int elapsedMs = 0,
    bool running = true,
  }) async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('liveNote', <String, Object?>{
        'slot': slot,
        'title': title,
        'text': text,
        'down': down,
        'endMs': endMs,
        'elapsedMs': elapsedMs,
        'running': running,
      });
    } catch (_) {
      // 通知放不出來不影響計時本身。
    }
  }

  /// 把通知欄的計時小卡收掉。
  Future<void> liveClear(int slot) async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('liveClear', <String, Object?>{'slot': slot});
    } catch (_) {
      // 收不掉就算了（倒數類的小卡時間到會自己消失）。
    }
  }

  /// 貪睡：[minutes] 分鐘後再響一次。
  Future<bool> alarmSnooze(int id, int minutes) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'alarmSnooze',
        <String, Object?>{'id': id, 'minutes': minutes},
      );
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 使用者是不是剛剛點了通知列的「下一個鬧鐘」，想直接打開鬧鐘頁。
  Future<bool> takeOpenAlarms() async {
    if (!kNativeEnabled) return false;
    try {
      return await _channel.invokeMethod<Object?>('takeOpenAlarms') == true;
    } catch (_) {
      return false;
    }
  }

  /// 使用者是不是剛剛點了桌面小工具的鈴鐺，想直接打開通知頁。
  Future<bool> takeOpenActivity() async {
    if (!kNativeEnabled) return false;
    try {
      return await _channel.invokeMethod<Object?>('takeOpenActivity') == true;
    } catch (_) {
      return false;
    }
  }

  /// 鬧鐘紀錄（原生端寫的，給使用者截圖或複製）。
  Future<String> alarmLog() async {
    if (!kNativeEnabled) return '';
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('alarmLog');
      return raw is String ? raw : '';
    } catch (_) {
      return '';
    }
  }

  Future<void> alarmLogAdd(String msg) async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('alarmLogAdd', <String, Object?>{'msg': msg});
    } catch (_) {
      // 紀錄寫不進去也沒關係。
    }
  }

  Future<void> alarmLogClear() async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('alarmLogClear');
    } catch (_) {
      // 同上。
    }
  }

  /// 剛剛響了、還沒處理的鬧鐘編號；沒有就是 -1。
  Future<int> alarmFired() async {
    if (!kNativeEnabled) return -1;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('alarmFired');
      return raw is int ? raw : -1;
    } catch (_) {
      return -1;
    }
  }

  /// 處理完了：清掉「剛剛響了」的記錄，並關掉通知的聲音。
  Future<void> alarmClear() async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('alarmClear');
    } catch (_) {
      // 清不掉就算了。
    }
  }

  /// 打開系統的「精準鬧鐘」權限頁（Android 12 以上）。
  Future<bool> alarmSettings() async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('alarmSettings');
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 現在就響手機原本的鬧鈴聲（選的音樂放不出來時用）。
  Future<void> alarmRingNow() async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('alarmRingNow');
    } catch (_) {
      // 響不了就算了。
    }
  }

  // ---------------------------------------------------------------
  // 錄音（檔案放在 App 自己的資料夾，不會出現在音樂庫）
  // ---------------------------------------------------------------

  Future<bool> _bool(String method, [Map<String, Object?>? args]) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(method, args);
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  Future<String> _str(String method, [Map<String, Object?>? args]) async {
    if (!kNativeEnabled) return 'error';
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(method, args);
      return raw is String ? raw : 'error';
    } catch (_) {
      return 'error';
    }
  }

  /// 開始錄音。回傳 'ok'、'busy' 或 'error'。
  Future<String> recStart(String name) =>
      _str('recStart', <String, Object?>{'name': name});

  Future<bool> recPause() => _bool('recPause');

  Future<bool> recResume() => _bool('recResume');

  /// 停止並儲存。回傳 'ok'、'short'（太短，沒有存）或 'error'。
  Future<String> recStop() => _str('recStop');

  /// 停止並丟掉這次錄音。
  Future<String> recDiscard() => _str('recDiscard');

  /// 已經錄好的檔案（新的在前面）：name、path、size、modified。
  Future<List<RecordingFile>> recList() async {
    if (!kNativeEnabled) return <RecordingFile>[];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('recList');
      final List<RecordingFile> out = <RecordingFile>[];
      if (raw is List) {
        for (final Object? e in raw) {
          if (e is Map) {
            final Object? name = e['name'];
            final Object? path = e['path'];
            final Object? size = e['size'];
            final Object? modified = e['modified'];
            if (name is String && path is String) {
              out.add(
                RecordingFile(
                  name: name,
                  path: path,
                  size: size is num ? size.toInt() : 0,
                  modified: modified is num ? modified.toInt() : 0,
                ),
              );
            }
          }
        }
      }
      return out;
    } catch (_) {
      return <RecordingFile>[];
    }
  }

  /// 最近一次剪、合併失敗的原因：[代碼, 技術說明]。代碼是 space／read／format／other；沒有就是空的。
  Future<List<String>> lastError() async {
    if (!kNativeEnabled) return <String>['', ''];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('lastError');
      if (raw is String && raw.isNotEmpty) {
        final int i = raw.indexOf('|');
        return i < 0 ? <String>[raw, ''] : <String>[raw.substring(0, i), raw.substring(i + 1)];
      }
    } catch (_) {
      // 讀不到原因就當作不知道。
    }
    return <String>['', ''];
  }

  Future<bool> recDelete(String path) =>
      _bool('recDelete', <String, Object?>{'path': path});

  /// 錄音移進垃圾桶（約 30 天）。
  Future<bool> recTrash(String path) => _bool('recTrash', <String, Object?>{'path': path});

  Future<bool> recRestore(String path) => _bool('recRestore', <String, Object?>{'path': path});

  Future<bool> recPurge(String path) => _bool('recPurge', <String, Object?>{'path': path});

  /// 錄音垃圾桶裡有哪些（超過 30 天的原生端會順便清掉）。
  /// 沒響成的鬧鐘（手機關機、重開機…）：原生端記下，這裡一次拿走。回傳它們原本該響的時間（毫秒）。
  Future<List<int>> missedTake() async {
    if (!kNativeEnabled) return <int>[];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('missedTake');
      return <int>[
        if (raw is List)
          for (final Object? e in raw)
            if (e is num) e.toInt(),
      ];
    } catch (_) {
      return <int>[];
    }
  }

  /// 手機儲存空間：[剩下, 全部]（位元組）。讀不到回傳空清單。
  Future<List<int>> storageInfo() async {
    if (!kNativeEnabled) return <int>[];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('storageInfo');
      if (raw is List && raw.length >= 2 && raw[0] is num && raw[1] is num) {
        return <int>[(raw[0] as num).toInt(), (raw[1] as num).toInt()];
      }
    } catch (_) {
      // 讀不到就不顯示。
    }
    return <int>[];
  }

  Future<List<RecTrashEntry>> recTrashList() async {
    if (!kNativeEnabled) return <RecTrashEntry>[];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('recTrashList');
      final List<RecTrashEntry> out = <RecTrashEntry>[];
      if (raw is List) {
        for (final Object? e in raw) {
          if (e is Map && e['path'] is String) {
            out.add(RecTrashEntry(
              name: '${e['name'] ?? ''}',
              path: e['path'] as String,
              at: (e['at'] as num?)?.toInt() ?? 0,
            ));
          }
        }
      }
      return out;
    } catch (_) {
      return <RecTrashEntry>[];
    }
  }

  /// 讓使用者挑一張照片，複製到 App 自己的資料夾。回傳檔案路徑；取消或失敗回傳空字串。
  Future<String> pickImage() async {
    if (!kNativeEnabled) return '';
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('pickImage');
      return raw is String ? raw : '';
    } catch (_) {
      return '';
    }
  }

  /// 背景工作各自做到幾 %（0 到 99）：工作代號 → 百分比。原生端還沒回報的是 -1。
  Future<Map<String, int>> jobProgress() async {
    if (!kNativeEnabled) return <String, int>{};
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('jobProgress');
      final Map<String, int> out = <String, int>{};
      if (raw is Map) {
        raw.forEach((Object? k, Object? v) {
          if (k is String && v is num) out[k] = v.toInt();
        });
      }
      return out;
    } catch (_) {
      return <String, int>{};
    }
  }

  /// 把歌的一段（[startMs] 到 [endMs]）存成 .m4a，並打開分享選單。
  /// 回傳：0 = 失敗，1 = 已打開分享，大於 1 = 新歌曲的編號（asSong）。
  Future<int> exportClip({
    required int songId,
    required int startMs,
    required int endMs,
    required String title,
    String? clipId,
    bool asSong = false,
    String? jobRun,
    String? jobOk,
    String? jobFail,
    String? jobKey,
  }) async {
    if (!kNativeEnabled) return 0;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('exportClip', <String, Object?>{
        'jobRun': jobRun,
        'jobOk': jobOk,
        'jobFail': jobFail,
        'jobKey': jobKey,
        'asSong': asSong,
        'songId': songId,
        'startMs': startMs,
        'endMs': endMs,
        'title': title,
        'clipId': clipId,
      });
      if (raw is num) return raw.toInt() > 1 ? raw.toInt() : 1;
      return raw == true ? 1 : 0;
    } catch (_) {
      return 0;
    }
  }

  /// 把幾首歌（依照給的順序）合成一首新歌，存在 Music/My Clip&Merge。回傳新歌的編號，失敗是 0。
  Future<int> mergeSongs({
    required List<int> songIds,
    required String title,
    String? jobRun,
    String? jobOk,
    String? jobFail,
    String? jobKey,
  }) async {
    if (!kNativeEnabled) return 0;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('mergeSongs', <String, Object?>{
        'jobRun': jobRun,
        'jobOk': jobOk,
        'jobFail': jobFail,
        'jobKey': jobKey,
        'songIds': songIds,
        'title': title,
      });
      if (raw is num && raw.toInt() > 0) return raw.toInt();
      return 0;
    } catch (_) {
      return 0;
    }
  }

  /// 把幾段錄音（依照給的順序）接成一段新錄音，放在錄音資料夾。成功回傳新檔案的位置，失敗是 null。
  Future<String?> mergeRecs({
    required List<String> paths,
    required String title,
    String? jobRun,
    String? jobOk,
    String? jobFail,
    String? jobKey,
  }) async {
    if (!kNativeEnabled) return null;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('mergeRecs', <String, Object?>{
        'jobRun': jobRun,
        'jobOk': jobOk,
        'jobFail': jobFail,
        'jobKey': jobKey,
        'paths': paths,
        'title': title,
      });
      return raw is String && raw.isNotEmpty ? raw : null;
    } catch (_) {
      return null;
    }
  }

  /// 把幾支影片（依照給的順序）接成一支新影片，不重新壓縮，所以影片的格式要一樣。成功回傳 true。
  Future<bool> mergeVideos({
    required List<int> videoIds,
    required String title,
    String? jobRun,
    String? jobOk,
    String? jobFail,
    String? jobKey,
  }) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('mergeVideos', <String, Object?>{
        'jobRun': jobRun,
        'jobOk': jobOk,
        'jobFail': jobFail,
        'jobKey': jobKey,
        'videoIds': videoIds,
        'title': title,
      });
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 每支影片一段「格式文字」：文字一樣，就代表可以直接接在一起；讀不到的影片是空字串。
  /// 原生沒有回答（或回的數量不對）就回傳空清單，呼叫的人要當作「還不知道」。
  Future<List<String>> videoFormatKeys(List<int> ids) async {
    if (!kNativeEnabled || ids.isEmpty) return <String>[];
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('videoFormatKeys', <String, Object?>{'ids': ids});
      if (raw is List) {
        return <String>[for (final Object? e in raw) e is String ? e : ''];
      }
    } catch (_) {
      // 讀不到就當作不知道。
    }
    return <String>[];
  }

  /// 剪一段影片（不重新壓縮）存到 Movies/Soundlight Clips。成功回傳 true。
  Future<bool> cutVideo({
    required int videoId,
    required int startMs,
    required int endMs,
    required String title,
    String? jobRun,
    String? jobOk,
    String? jobFail,
    String? jobKey,
  }) async {
    if (!kNativeEnabled) return false;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('cutVideo', <String, Object?>{
        'jobRun': jobRun,
        'jobOk': jobOk,
        'jobFail': jobFail,
        'jobKey': jobKey,
        'videoId': videoId,
        'startMs': startMs,
        'endMs': endMs,
        'title': title,
      });
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// 把存好的片段先在背景轉成音檔（已經轉過就直接回傳）。回傳檔案完整路徑，失敗是 null。
  Future<String?> renderClip({
    required String clipId,
    required int songId,
    required int startMs,
    required int endMs,
  }) async {
    if (!kNativeEnabled) return null;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('renderClip', <String, Object?>{
        'clipId': clipId,
        'songId': songId,
        'startMs': startMs,
        'endMs': endMs,
      });
      return raw is String && raw.isNotEmpty ? raw : null;
    } catch (_) {
      return null;
    }
  }

  /// 片段刪掉時，一起刪掉轉好的音檔。
  Future<void> deleteClipFile(String clipId) async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('deleteClipFile', <String, Object?>{'clipId': clipId});
    } catch (_) {
      // 刪不掉就算了。
    }
  }

  /// 告訴桌面小工具現在在播什麼。[title] 空白代表沒有在播。
  /// 桌面小工具上的「隨機／重複／愛心」按鈕：原生那邊只能通知 App，這裡接到之後交給 [onCommand]。
  void listenWidgetCommands(void Function(String name) onCommand) {
    if (!kNativeEnabled) return;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'widgetCommand' && call.arguments is String) {
        onCommand(call.arguments as String);
      }
      return null;
    });
  }

  Future<void> widgetUpdate({
    required String title,
    required String artist,
    required bool playing,
    required String idleTitle,
    required String idleText,
    bool shuffle = false,
    int repeat = 0,
    bool fav = false,
    int songId = 0,
    String coverPath = '',
    String nextAlarm = '',
    bool unread = false,
  }) async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('widgetUpdate', <String, Object?>{
        'nextAlarm': nextAlarm,
        'unread': unread,
        'title': title,
        'artist': artist,
        'playing': playing,
        'idleTitle': idleTitle,
        'idleText': idleText,
        'shuffle': shuffle,
        'repeat': repeat,
        'fav': fav,
        'songId': songId,
        'coverPath': coverPath,
      });
    } catch (_) {
      // 小工具更新不了就算了，不影響播放。
    }
  }

  /// 分享一部影片。
  Future<bool> shareVideo(int id, String title) =>
      _bool('shareVideo', <String, Object?>{'id': id, 'title': title});

  /// 把一張圖片（PNG）存到相簿並打開分享選單。
  Future<bool> shareImage(Uint8List bytes, String title) =>
      _bool('shareImage', <String, Object?>{'bytes': bytes, 'title': title});

  /// 分享一個錄音檔。
  Future<bool> recShare(String path, String title) =>
      _bool('recShare', <String, Object?>{'path': path, 'title': title});

  /// 打開手機的相機錄影。[ownFolder] 為 true 時請相機直接存進 Movies/Soundlight Clips。
  /// 回傳 'ok'（錄好了，在 Soundlight 資料夾）、'ok_cam'（錄好了，相機放在它自己的資料夾）、'cancel'（取消）或 'error'。
  Future<String> recordVideo({bool ownFolder = true}) async {
    if (!kNativeEnabled) return 'error';
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'recordVideo',
        <String, Object?>{'ownFolder': ownFolder},
      );
      return raw is String ? raw : 'error';
    } catch (_) {
      return 'error';
    }
  }

  /// 打開手機的相機拍照，存進 Pictures/Soundlight。回傳 'ok'、'cancel'、'old'（Android 10 以前不支援）或 'error'。
  Future<String> takePhoto() async {
    if (!kNativeEnabled) return 'error';
    try {
      final Object? raw = await _channel.invokeMethod<Object?>('takePhoto');
      return raw is String ? raw : 'error';
    } catch (_) {
      return 'error';
    }
  }

  /// 能不能改系統設定（要用來換鈴聲，要使用者到設定裡打開）。
  Future<bool> canWriteSettings() async {
    if (!kNativeEnabled) return false;
    return _bool('canWriteSettings');
  }

  /// 打開「允許修改系統設定」的頁面。
  Future<bool> openWriteSettings() => _bool('openWriteSettings');

  /// 把歌（[songId]）或錄音（[path]）設成鈴聲。[kind]：'ringtone'、'notification'、'alarm'。
  Future<bool> setRingtone({
    int? songId,
    String? path,
    required String kind,
    required String title,
  }) =>
      _bool('setRingtone', <String, Object?>{
        'songId': songId,
        'path': path,
        'kind': kind,
        'title': title,
      });

  Future<bool> recRename(String path, String name) =>
      _bool('recRename', <String, Object?>{'path': path, 'name': name});

  Future<bool> recPlay(String path) =>
      _bool('recPlay', <String, Object?>{'path': path});

  Future<void> recPlayStop() => _bool('recPlayStop');

  Future<bool> recPlaying() => _bool('recPlaying');

  // ---------------------------------------------------------------
  // 試聽（選鬧鐘聲音時）
  // ---------------------------------------------------------------

  /// 試聽一首：kind 是 'song'（歌曲編號）或 'tune'（內建音樂名稱）。
  Future<bool> previewPlay(String kind, String value) =>
      _bool('previewPlay', <String, Object?>{'kind': kind, 'value': value});

  Future<void> previewStop() => _bool('previewStop');

  Future<bool> previewPlaying() => _bool('previewPlaying');

  Future<MediaOutcome> trash(List<int> ids) => _media('trash', ids);

  /// 影片、相片移進系統垃圾桶（系統會跳出確認視窗）。
  Future<MediaOutcome> trashVideos(List<int> ids) => _media('trashVideo', ids);
  Future<MediaOutcome> trashImages(List<int> ids) => _media('trashImage', ids);
  Future<MediaOutcome> restoreVideos(List<int> ids) => _media('restoreVideo', ids);
  Future<MediaOutcome> restoreImages(List<int> ids) => _media('restoreImage', ids);
  Future<MediaOutcome> deleteImages(List<int> ids) => _media('deleteImage', ids);

  /// 永久刪除影片（系統會跳出確認視窗）。
  Future<MediaOutcome> deleteVideos(List<int> ids) => _media('deleteVideo', ids);

  /// 把 App 收到背景（貪睡之後用，讓螢幕自己熄掉）。
  Future<void> closeApp() async {
    if (!kNativeEnabled) return;
    try {
      await _channel.invokeMethod<Object?>('closeApp');
    } catch (_) {
      // 收不起來就算了。
    }
  }

  /// 從垃圾桶還原。
  Future<MediaOutcome> restore(List<int> ids) => _media('restore', ids);

  /// 永久刪除（不能復原；系統會跳出一個確認視窗）。
  Future<MediaOutcome> deleteForever(List<int> ids) => _media('deleteForever', ids);

  Future<MediaOutcome> _media(String method, List<int> ids) async {
    if (!kNativeEnabled || ids.isEmpty) return MediaOutcome.error;
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        method,
        <String, Object?>{'ids': ids},
      );
      return _parseOutcome(raw);
    } catch (_) {
      return MediaOutcome.error;
    }
  }
}

const NativeTools nativeTools = NativeTools();

/// 毫秒時間 → 「HH:mm」（通知小卡上寫幾點響用）。
String clockText(int ms) {
  final DateTime t = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int v) => v < 10 ? '0$v' : '$v';
  return '${two(t.hour)}:${two(t.minute)}';
}
