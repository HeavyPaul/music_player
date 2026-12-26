// 這個檔案管「資料和動作」：歌曲清單、我的最愛、播放清單、播放佇列、片段，還有播放器本身。
// 畫面只負責顯示；需要資料或要做事情時，都來找下面的 app。

import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'backup.dart';
import 'bg_job.dart';
import 'config.dart';
import 'eq_controller.dart';
import 'i18n.dart';
import 'lyrics_service.dart';
import 'native_tools.dart';
import 'play_log.dart';
import 'playback_fx.dart';
import 'queue_model.dart';
import 'stall_guard.dart';
import 'start_guard.dart';
import 'wave_art.dart';
import 'settings.dart';
import 'util.dart' show prettyName;
import 'widget_sync.dart' show nextAlarmLabel;

enum SongSort { title, artist, added }

String artistOf(SongModel s) {
  final String? a = s.artist;
  if (a == null || a.isEmpty || a == '<unknown>') {
    return trNow('unknown_artist');
  }
  return a;
}

String albumOf(SongModel s) {
  final String? a = s.album;
  if (a == null || a.isEmpty || a == '<unknown>') {
    return trNow('unknown_album');
  }
  return a;
}

int durationMs(SongModel s) => s.duration ?? 0;

int addedAt(SongModel s) => s.dateAdded ?? 0;

/// 使用者自己建立的播放清單。
class UserPlaylist {
  UserPlaylist({required this.id, required this.name, List<int>? songIds})
      : songIds = songIds ?? <int>[];

  final String id;
  String name;
  final List<int> songIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'songs': songIds,
      };

  factory UserPlaylist.fromJson(Map<String, dynamic> j) {
    final List<int> ids = <int>[];
    final dynamic raw = j['songs'];
    if (raw is List) {
      for (final dynamic e in raw) {
        if (e is num) ids.add(e.toInt());
      }
    }
    return UserPlaylist(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      songIds: ids,
    );
  }
}

/// 拆開的結果。
class SplitParts {
  const SplitParts(this.artist, this.title);

  final String artist;
  final String title;
}

/// 把「歌手 - 歌名」這種標題拆成兩段。拆不開就是 null。
/// 破折號至少要有一邊是空格（所以 Jay-Z、T-Pain 這種不會被拆開）；後面常見的 [Official Video]、(Audio) 之類會一起拿掉。
SplitParts? splitArtistTitle(String raw) {
  final RegExpMatch? m = RegExp(r'\s+[-–—]\s*|\s*[-–—]\s+').firstMatch(raw);
  if (m == null) return null;
  final String artist = raw.substring(0, m.start).trim();
  String title = raw.substring(m.end).trim();
  title = title
      .replaceAll(
        RegExp(
          r'\s*[\[\(（【](?:[^\]\)）】]*\b)?(?:official|audio|video|lyrics?|visuali[sz]er|mv|hd|4k|music video|歌词|歌詞|官方|完整版)(?:\b[^\]\)）】]*)?[\]\)）】]',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
  if (artist.isEmpty || title.isEmpty || artist.length > 60) return null;
  return SplitParts(artist, title);
}

/// 使用者存下來的「片段」：某首歌的第幾秒到第幾秒。
class SavedClip {
  SavedClip({
    required this.id,
    required this.songId,
    required this.name,
    required this.startMs,
    required this.endMs,
    this.free = false,
  });

  final String id;
  final int songId;
  String name;
  final int startMs;
  final int endMs;

  /// 免費版時存的片段。免費版只留一個：再存新的，這個就會被取代。
  /// VIP 時存的（或是備份還原回來的）不是 free，永遠不會被覆蓋。
  final bool free;

  int get lengthMs => endMs - startMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'song': songId,
        'name': name,
        'start': startMs,
        'end': endMs,
        if (free) 'free': true,
      };

  static SavedClip? fromJson(Map<String, dynamic> j) {
    final dynamic song = j['song'];
    final dynamic start = j['start'];
    final dynamic end = j['end'];
    if (song is! num || start is! num || end is! num) return null;
    final int s = start.toInt();
    final int e = end.toInt();
    if (s < 0 || e <= s) return null;
    return SavedClip(
      id: (j['id'] ?? '').toString(),
      songId: song.toInt(),
      name: (j['name'] ?? '').toString(),
      startMs: s,
      endMs: e,
      free: j['free'] == true,
    );
  }
}

const int kDayMs = 24 * 60 * 60 * 1000;

/// 手機會把垃圾桶裡的東西保留大約 30 天，然後自己清掉。
const int kTrashKeepMs = 30 * kDayMs;

/// 一首被刪除（放進系統垃圾桶）的歌。這裡只記「最近刪除」頁面要顯示的資料。
class TrashedSong {
  TrashedSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.at,
  });

  final int id;
  final String title;

  /// 沒有演出者資料的時候是空字串。
  final String artist;
  final int durationMs;

  /// 刪除的時間（毫秒）。
  final int at;

  int get expiresAt => at + kTrashKeepMs;

  /// 還剩幾天（無條件進位）。已經到期就是 0。
  int daysLeft(int nowMs) {
    final int left = expiresAt - nowMs;
    if (left <= 0) return 0;
    return (left + kDayMs - 1) ~/ kDayMs;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'artist': artist,
        'ms': durationMs,
        'at': at,
      };

  static TrashedSong? fromJson(Map<String, dynamic> j) {
    final dynamic id = j['id'];
    final dynamic at = j['at'];
    if (id is! num || at is! num) return null;
    final dynamic ms = j['ms'];
    return TrashedSong(
      id: id.toInt(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      durationMs: ms is num ? ms.toInt() : 0,
      at: at.toInt(),
    );
  }
}

/// 現在這首歌正在進行的「只聽這一段」。
class AbSegment {
  const AbSegment({
    required this.uid,
    required this.startMs,
    required this.endMs,
    required this.loop,
  });

  /// 套用在佇列裡的哪一格。換歌時就會自動取消。
  final int uid;
  final int startMs;
  final int endMs;

  /// true＝一直重複這一段；false＝這一段播完就接下一首。
  final bool loop;
}

/// 整個 App 共用同一個控制器。
final AppController app = AppController();

class AppController extends ChangeNotifier {
  final AudioPlayer player = AudioPlayer();
  final OnAudioQuery _query = OnAudioQuery();
  final Random _rnd = Random();
  bool _started = false;

  // ---- 音樂庫 ----
  bool loading = true;
  bool denied = false;
  String? error;
  List<SongModel> songs = <SongModel>[];
  List<SongModel> sorted = <SongModel>[];

  SongSort sortMode = SongSort.title;
  final Map<int, SongModel> _byId = <int, SongModel>{};

  /// 使用者自己改的歌名（只改 App 裡顯示的，不動手機裡的檔案）。
  final Map<int, String> _titles = <int, String>{};

  /// 自己改的歌手名、自己選的封面圖（只存在 App 裡，不會改到手機裡的歌曲檔案）。
  final Map<int, String> _artists = <int, String>{};
  final Map<int, String> _covers = <int, String>{};

  /// 這首歌自己選的封面圖檔路徑；沒選過就是 null。
  String? coverPathOf(int id) => _covers[id];

  /// 看過的所有歌（不會清掉），讓佇列裡的歌隨時都找得到資料。
  final Map<int, SongModel> _known = <int, SongModel>{};

  // ---- 使用者資料（存在手機裡）----
  final List<int> _favOrder = <int>[];
  final Set<int> _favSet = <int>{};
  final Map<int, int> _counts = <int, int>{};
  final List<int> _recent = <int>[];
  final List<UserPlaylist> playlists = <UserPlaylist>[];
  final List<SavedClip> clips = <SavedClip>[];

  /// 「最近刪除」：刪掉、還在垃圾桶裡的歌（新的在前面）。
  final List<TrashedSong> trashed = <TrashedSong>[];

  /// 這次開著 App 的時候刪掉的歌（用來把它們從佇列和片段裡拿掉）。
  final Set<int> _gone = <int>{};

  // ---- 播放狀態 ----
  final QueueModel _q = QueueModel();
  ConcatenatingAudioSource? _src;
  Future<void> _chain = Future<void>.value();
  SongModel? current;
  int? _lastRecordedId;
  bool shuffleOn = false;
  AbSegment? segment;
  StreamSubscription<Duration>? _segSub;
  int _segSeekAt = 0;

  int _startSeq = 0;

  // ---- 看守「剛點的歌被播放器自己跳掉」：偵測到就重新載入一次（判斷條件在 start_guard.dart）----
  int _userCmds = 0; // 我們自己下過幾次換歌、改佇列的指令
  int _guardSeq = -1; // 正在看守的那一次載入（-1＝沒有）
  int _guardUid = -1; // 那次要播的那一格
  int _guardCmds = 0; // 點歌當下的指令數
  int _guardOkAt = 0; // 載入完成的時間（0＝還沒完成）
  bool _guardSeen = false; // 播放器真的停在那一格過
  int _guardTries = 0; // 已經補救過幾次
  int _guardSongMs = -1; // 那首歌的長度（毫秒）

  // =====================================================================
  // 啟動
  // =====================================================================

  Future<void> init() async {
    if (_started) return;
    _started = true;
    unawaited(playLog.load());
    playLog.add('app started');
    _hookPlayLog();
    player.sequenceStateStream.listen(_onSequence);
    fx.attach(player, () => segment != null);
    unawaited(eq.attach(player));
    await _loadPrefs();
    await _loadPodPos();
    await _loadClipSongs();
    try {
      await player.setLoopMode(_savedLoop);
    } catch (_) {
      // 設定失敗就維持不重複。
    }
    notifyListeners();
    await loadLibrary();
  }

  // =====================================================================
  // 播放記錄，和「音樂卡住」的自動恢復
  // =====================================================================

  Timer? _watchdog;
  int _wdPos = -1;
  int _wdBadSince = 0;
  bool _recovering = false;
  final List<int> _recoverTimes = <int>[];

  // ---- 卡住的快速補救（判斷條件在 stall_guard.dart）----
  Timer? _stallTimer; // 轉圈超過 kStallFastMs 就叫醒我們
  int _loadsInFlight = 0; // 正在載入中的「開始播」次數（載入慢的時候不算卡住）
  int _loadStartedAt = 0; // 最近一次「開始播」是什麼時候要求的

  /// 正在載入歌（最多算 60 秒；載入本身有 25／45 秒的時間限制，萬一哪裡真的卡死也不會讓看門狗一直失靈）。
  bool get _loadingNow =>
      _loadsInFlight > 0 && DateTime.now().millisecondsSinceEpoch - _loadStartedAt < 60000;
  final List<int> _fastRecoverTimes = <int>[];
  int _lastFixSong = -1; // 最近一次補救的是哪首
  int _lastFixAt = 0;
  int _sameSongFixes = 0; // 同一首兩分鐘內又卡住第幾次
  StreamSubscription<Duration>? _handoffSub;
  int _handoffIdx = -2; // 已經由 App 自己切過的那一格（-2＝還沒有）
  int _cmdsSeenBySeq = 0; // 上一次換歌的時候，我們下過幾次指令（用來分辨「自己接下去」和「按的」）
  SongModel? _prevSong; // 換歌之前播的那一首（寫進播放記錄用）

  /// 把播放器的狀態變化和錯誤寫進播放記錄（設定 > 播放記錄），並開始每 3 秒看一次有沒有卡住。
  void _hookPlayLog() {
    ProcessingState lastPs = player.processingState;
    bool lastPlaying = player.playing;
    player.playerStateStream.listen(
      (PlayerState st) {
        if (st.processingState == lastPs && st.playing == lastPlaying) return;
        lastPs = st.processingState;
        lastPlaying = st.playing;
        playLog.add('player: playing=${st.playing} ${st.processingState.name} pos=${player.position.inMilliseconds}ms song=${current?.id}');
        _listenSync(st.playing);
        _stallWatch(st);
      },
      onError: (Object e, StackTrace st) => playLog.add('player state error: $e'),
    );
    player.playbackEventStream.listen(
      (PlaybackEvent e) {},
      onError: (Object e, StackTrace st) => playLog.add('PLAYER ERROR: $e'),
    );
    _watchdog ??= Timer.periodic(const Duration(seconds: 3), (Timer t) => _watchTick());
    _handoffSub ??= player.positionStream.listen(_onHandoffPos);
  }

  /// 播放中卻「載入中／轉圈」：計時，超過 [kStallFastMs] 還在轉就馬上重新載入這一首
  /// （只看手機裡的歌；電台、Podcast 靠網路，慢一點是正常的）。狀態一恢復就取消計時。
  void _stallWatch(PlayerState st) {
    final bool waiting = st.playing &&
        (st.processingState == ProcessingState.buffering || st.processingState == ProcessingState.loading);
    if (!waiting) {
      _stallTimer?.cancel();
      _stallTimer = null;
      return;
    }
    if (_stallTimer != null) return; // 這一段轉圈已經在計時了
    _stallTimer = Timer(const Duration(milliseconds: kStallFastMs), _stallFire);
  }

  void _stallFire() {
    _stallTimer = null;
    final SongModel? s = current;
    if (!player.playing || s == null || s.id <= -1000) return;
    final ProcessingState ps = player.processingState;
    if (ps != ProcessingState.buffering && ps != ProcessingState.loading) return;
    if (_recovering || _loadingNow) {
      // 自己正在載入（可能是載入比較慢）：晚一點再看一次。
      _stallTimer = Timer(const Duration(milliseconds: kStallFastMs), _stallFire);
      return;
    }
    unawaited(recoverPlayback(resume: true, why: 'stuck ${ps.name} for ${kStallFastMs ~/ 1000}s', fast: true));
  }

  SongModel? _songOfChild(AudioSource c) {
    if (c is! IndexedAudioSource) return null;
    final Object? tag = c.tag;
    if (tag is! MediaItem) return null;
    final int? id = int.tryParse(tag.id);
    return id == null ? null : _known[id];
  }

  /// 這一首快播完了，而且下一首的檔案格式跟這一首不一樣（例如 m4a 接 mp3）：
  /// 播放器自己「無縫接歌」的時候偶爾會卡住不動，所以改由我們在最後半秒自己切到下一首
  /// （跟按「下一首」一樣，那條路每次都很快）。格式一樣的照舊無縫接歌。
  void _onHandoffPos(Duration pos) {
    if (!player.playing || _recovering || _loadingNow || segment != null) return;
    final Duration? d = player.duration;
    if (d == null) return;
    final int dur = d.inMilliseconds;
    final int p = pos.inMilliseconds;
    if (dur <= 0 || dur - p > 3000) return; // 還早，什麼都不用做
    if (player.loopMode == LoopMode.one) return;
    final ConcatenatingAudioSource? src = _src;
    final int idx = player.currentIndex ?? -1;
    if (src == null || idx < 0 || idx + 1 >= src.children.length || _handoffIdx == idx) return;
    if (!shouldHandOff(posMs: p, durMs: dur, speed: player.speed)) return;
    final SongModel? a = _songOfChild(src.children[idx]);
    final SongModel? b = _songOfChild(src.children[idx + 1]);
    if (a == null || b == null || a.id <= -1000 || b.id <= -1000) return;
    if (!familyChanges(a.fileExtension, b.fileExtension)) return;
    _handoffIdx = idx;
    _userCmds++;
    playLog.add('handoff: song ${a.id} (${a.fileExtension}) -> ${b.id} (${b.fileExtension}) at ${p}ms of ${dur}ms: the format changes, the app switches tracks itself');
    unawaited(player.seek(Duration.zero, index: idx + 1));
  }

  /// 在播放中，但「載入中／轉圈／沒有前進」連續超過 12 秒（只看手機裡的歌）：重新載入這一首，接回原本的位置。
  void _watchTick() {
    if (!player.playing || _recovering || _loadingNow) {
      _wdBadSince = 0;
      _wdPos = player.position.inMilliseconds;
      return;
    }
    final SongModel? s = current;
    if (s == null || s.id <= -1000) {
      _wdBadSince = 0; // 電台、Podcast 靠網路，慢一點是正常的
      return;
    }
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int pos = player.position.inMilliseconds;
    final ProcessingState ps = player.processingState;
    final bool moved = pos != _wdPos;
    _wdPos = pos;
    final bool bad = ps == ProcessingState.idle ||
        ps == ProcessingState.loading ||
        ps == ProcessingState.buffering ||
        (ps == ProcessingState.ready && !moved);
    if (!bad) {
      _wdBadSince = 0;
      return;
    }
    if (_wdBadSince == 0) {
      _wdBadSince = now;
      return;
    }
    if (now - _wdBadSince < 12000) return;
    _wdBadSince = 0;
    unawaited(recoverPlayback(resume: true, why: 'stuck ${ps.name} for 12s'));
  }

  /// 重新載入現在這一首，接回原本的位置（[resume] 為 true 才會接著播）。
  /// 一般的補救 5 分鐘內最多試 3 次；[fast]（轉圈 2 秒就補救）10 分鐘內最多 4 次，免得一直重來。
  /// 同一首歌兩分鐘內重載了兩次還是卡住，第三次就直接跳到下一首（並告訴使用者）。
  Future<void> recoverPlayback({required bool resume, required String why, bool fast = false}) async {
    if (_recovering) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    final List<int> times = fast ? _fastRecoverTimes : _recoverTimes;
    times.removeWhere((int t) => now - t > (fast ? 600000 : 300000));
    final int cap = fast ? 4 : 3;
    if (times.length >= cap) {
      playLog.add('recover skipped ($why): already tried $cap times in ${fast ? 10 : 5} minutes');
      return;
    }
    final int at = _q.curIndex;
    if (at < 0 || at >= _q.entries.length) return;
    final SongModel? s0 = current;
    if (s0 != null) {
      if (s0.id == _lastFixSong && now - _lastFixAt < 120000) {
        _sameSongFixes++;
      } else {
        _sameSongFixes = 0;
      }
      _lastFixSong = s0.id;
      _lastFixAt = now;
      if (fast && _sameSongFixes >= 2 && player.hasNext) {
        // 重載兩次這首還是卡住：不再重載，換下一首，免得一直停在這裡。
        _sameSongFixes = 0;
        playLog.add('recover ($why): song ${s0.id} is still stuck after 2 reloads: skipping to the next song');
        noteFail(trNow('play_stuck_skipped', <String, String>{'name': s0.title}));
        _userCmds++;
        unawaited(_skip(1));
        return;
      }
    }
    times.add(now);
    _recovering = true;
    try {
      final int posMs = player.position.inMilliseconds;
      final SongModel? p0 = _prevSong;
      playLog.add('recover ($why): song=${current?.id} pos=${posMs}ms resume=$resume previous=${p0?.id} (${p0?.fileExtension})');
      final SongModel? s = current;
      if (s != null) unawaited(playLog.addSongInfo(s));
      await _startFromModel(at, retry: true, recovered: true, startMs: posMs, autoPlay: resume);
      playLog.add('recover done: playing=${player.playing} ${player.processingState.name}');
    } catch (e) {
      playLog.add('recover failed: $e');
    } finally {
      _recovering = false;
    }
  }

  /// 錄音開始或結束的時候：音樂本來在播，卻被系統停掉或卡住，就接回來（最多看 3 次，每次隔 1.5 秒）。
  Future<void> keepPlaying(String why) async {
    final SongModel? s = current;
    if (s == null) return;
    for (int round = 1; round <= 3; round++) {
      final int p0 = player.position.inMilliseconds;
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final ProcessingState ps = player.processingState;
      if (ps == ProcessingState.completed) return;
      final bool moved = player.position.inMilliseconds != p0;
      if (player.playing && ps == ProcessingState.ready && moved) return; // 一切正常
      playLog.add('$why: round $round: music is not running (playing=${player.playing} ${ps.name} moved=$moved)');
      if (round < 3 && ps != ProcessingState.idle) {
        try {
          await player.play();
        } catch (e) {
          playLog.add('$why: play() failed: $e');
        }
      } else {
        if (s.id > -1000) await recoverPlayback(resume: true, why: why);
        return;
      }
    }
  }

  LoopMode _savedLoop = LoopMode.off;

  /// 播放器目前的清單有幾首、播到第幾首（給單循環時的「下一首／上一首」用）。
  int _seqLen = 0;
  int _seqIndex = -1;

  /// 讓所有聽著 app 的畫面重新整理一次（例如換語言之後）。
  void refresh() {
    if (songs.isNotEmpty) {
      _rebuildDerived();
    }
    notifyListeners();
  }

  Future<void> _loadPrefs() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();

      try {
        final Object? t = jsonDecode(p.getString('song_titles') ?? '{}');
        if (t is Map) {
          t.forEach((Object? k, Object? v) {
            final int? id = int.tryParse('$k');
            if (id != null && v is String && v.trim().isNotEmpty) {
              _titles[id] = v;
            }
          });
        }
      } catch (_) {
        // 壞掉就當作沒改過。
      }

      for (final List<Object> spec in <List<Object>>[
        <Object>['song_artists', _artists],
        <Object>['song_covers', _covers],
      ]) {
        try {
          final Object? t = jsonDecode(p.getString(spec[0] as String) ?? '{}');
          final Map<int, String> into = spec[1] as Map<int, String>;
          if (t is Map) {
            t.forEach((Object? k, Object? v) {
              final int? id = int.tryParse('$k');
              if (id != null && v is String && v.trim().isNotEmpty) into[id] = v;
            });
          }
        } catch (_) {
          // 壞掉就當作沒改過。
        }
      }

      final List<String> fav = p.getStringList('fav') ?? <String>[];
      for (final String e in fav) {
        final int? id = int.tryParse(e);
        if (id != null && _favSet.add(id)) _favOrder.add(id);
      }

      final List<String> rec = p.getStringList('recent') ?? <String>[];
      for (final String e in rec) {
        final int? id = int.tryParse(e);
        if (id != null) _recent.add(id);
      }

      final String? counts = p.getString('counts');
      if (counts != null && counts.isNotEmpty) {
        final dynamic decoded = jsonDecode(counts);
        if (decoded is Map) {
          decoded.forEach((dynamic k, dynamic v) {
            final int? id = int.tryParse(k.toString());
            if (id != null && v is num) _counts[id] = v.toInt();
          });
        }
      }

      final String? pl = p.getString('playlists');
      if (pl != null && pl.isNotEmpty) {
        final dynamic decoded = jsonDecode(pl);
        if (decoded is List) {
          for (final dynamic item in decoded) {
            if (item is Map) {
              playlists.add(
                UserPlaylist.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
        _renameLegacyCuts();
      }

      final String? cl = p.getString('clips');
      if (cl != null && cl.isNotEmpty) {
        final dynamic decoded = jsonDecode(cl);
        if (decoded is List) {
          for (final dynamic item in decoded) {
            if (item is Map) {
              final SavedClip? c =
                  SavedClip.fromJson(Map<String, dynamic>.from(item));
              if (c != null) clips.add(c);
            }
          }
        }
      }

      final String? trashJson = p.getString('trash');
      if (trashJson != null && trashJson.isNotEmpty) {
        final dynamic decoded = jsonDecode(trashJson);
        if (decoded is List) {
          for (final dynamic item in decoded) {
            if (item is Map) {
              final TrashedSong? t =
                  TrashedSong.fromJson(Map<String, dynamic>.from(item));
              if (t != null) trashed.add(t);
            }
          }
        }
      }

      final int? sortIdx = p.getInt('sort');
      if (sortIdx != null && sortIdx >= 0 && sortIdx < SongSort.values.length) {
        sortMode = SongSort.values[sortIdx];
      }

      shuffleOn = p.getBool('shuffle') ?? false;
      final int? loopIdx = p.getInt('loop');
      if (loopIdx != null && loopIdx >= 0 && loopIdx < LoopMode.values.length) {
        _savedLoop = LoopMode.values[loopIdx];
      }
    } catch (_) {
      // 讀不到就當作第一次使用，不影響播放。
    }
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setStringList(
        'fav',
        _favOrder.map((int e) => e.toString()).toList(),
      );
      await p.setStringList(
        'recent',
        _recent.map((int e) => e.toString()).toList(),
      );
      final Map<String, int> counts = <String, int>{};
      _counts.forEach((int k, int v) {
        counts[k.toString()] = v;
      });
      await p.setString('counts', jsonEncode(counts));
      await p.setString(
        'playlists',
        jsonEncode(playlists.map((UserPlaylist e) => e.toJson()).toList()),
      );
      await p.setString(
        'clips',
        jsonEncode(clips.map((SavedClip e) => e.toJson()).toList()),
      );
      await p.setString(
        'trash',
        jsonEncode(trashed.map((TrashedSong e) => e.toJson()).toList()),
      );
      await p.setInt('sort', sortMode.index);
      await p.setBool('shuffle', shuffleOn);
      await p.setInt('loop', player.loopMode.index);
    } catch (_) {
      // 存不到就算了，下次再存。
    }
  }

  // =====================================================================
  // 備份與還原
  // =====================================================================

  static String _artistRaw(SongModel s) {
    final String? a = s.artist;
    return (a == null || a == '<unknown>') ? '' : a;
  }

  SongKey? _keyOf(int id) {
    final SongModel? s = _known[id] ?? _byId[id];
    if (s == null) return null;
    return SongKey(
      title: s.title,
      artist: _artistRaw(s),
      lenMs: durationMs(s),
      file: fileBase(s.data),
    );
  }

  /// 做出備份檔的內容（一段文字）：播放清單、最愛、片段、播放次數、自己輸入的歌詞和幾個設定。
  Future<String> buildBackup(
    String version, {
    List<Map<String, dynamic>> alarmList = const <Map<String, dynamic>>[],
    Map<String, dynamic> alarmOpts = const <String, dynamic>{},
  }) async {
    final Set<int> want = <int>{..._favOrder, ..._counts.keys};
    for (final Map<String, dynamic> a in alarmList) {
      final Object? src = a['source'];
      if (src is String && src.startsWith('song:')) {
        final int? sid = int.tryParse(src.substring(5));
        if (sid != null) want.add(sid);
      }
    }
    for (final UserPlaylist p in playlists) {
      want.addAll(p.songIds);
    }
    for (final SavedClip c in clips) {
      want.add(c.songId);
    }
    final Map<int, String> lyrics = await LyricsStore.allManual();
    want.addAll(lyrics.keys);
    final Map<int, SongKey> keys = <int, SongKey>{};
    for (final int id in want) {
      final SongKey? k = _keyOf(id);
      if (k != null) keys[id] = k;
    }
    final Map<String, dynamic> data = assembleBackup(
      version: version,
      created: DateTime.now().millisecondsSinceEpoch,
      keys: keys,
      fav: List<int>.of(_favOrder),
      counts: Map<int, int>.of(_counts),
      playlists: playlists.map((UserPlaylist p) => p.toJson()).toList(),
      clips: clips.map((SavedClip c) => c.toJson()).toList(),
      lyrics: lyrics,
      options: <String, dynamic>{
        'lang': settings.langCode,
        'lyrics_auto': settings.lyricsAuto,
        'sort': sortMode.index,
        'xfade': fx.fadeSec,
      },
      alarmList: alarmList,
      alarmOptions: alarmOpts,
    );
    return jsonEncode(data);
  }

  /// 讀備份檔，把裡面的資料「加進」這支手機（不會刪掉現在已經有的東西）。
  /// 要先有音樂庫：備份裡的歌要靠歌名、演出者、長度、檔名對回這支手機上的歌。
  Future<RestoreReport> restoreBackup(String text) async {
    final Map<String, dynamic>? data = parseBackup(text);
    if (data == null) return const RestoreReport(RestoreStatus.badFile);
    if (songs.isEmpty) return const RestoreReport(RestoreStatus.noLibrary);

    final SongMatcher matcher = SongMatcher(
      songs
          .map(
            (SongModel s) => LibEntry(
              id: s.id,
              title: s.title,
              artist: _artistRaw(s),
              lenMs: durationMs(s),
              path: s.data,
            ),
          )
          .toList(),
    );
    final Map<int, int> map = mapSongs(data, matcher);
    final int total = songTotal(data);
    int favAdded = 0;
    int plDone = 0;
    int clipsAdded = 0;
    int lyricsAdded = 0;
    int plChanges = 0;
    final Map<String, String> plMap = <String, String>{};
    final Map<String, String> clipMap = <String, String>{};
    int seq = 0;
    final String stamp = DateTime.now().microsecondsSinceEpoch.toString();
    String nextId() => 'r${stamp}_${seq++}';

    // 我的最愛：加在原本的後面。
    for (final int old in intList(data['fav'])) {
      final int? n = map[old];
      if (n != null && _favSet.add(n)) {
        _favOrder.add(n);
        favAdded++;
      }
    }

    // 播放次數：兩邊取比較大的。
    final Object? rawCounts = data['counts'];
    if (rawCounts is Map) {
      rawCounts.forEach((dynamic k, dynamic v) {
        final int? old = idOf(k);
        final int? n = old == null ? null : map[old];
        if (n != null && v is num && v.toInt() > (_counts[n] ?? 0)) {
          _counts[n] = v.toInt();
        }
      });
    }

    // 播放清單：名字一樣的就合併，沒有的就新增。
    final Object? rawPl = data['playlists'];
    if (rawPl is List) {
      for (final Object? item in rawPl) {
        if (item is! Map) continue;
        final String name = (item['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        UserPlaylist? target;
        for (final UserPlaylist p in playlists) {
          if (p.name.trim().toLowerCase() == name.toLowerCase()) {
            target = p;
            break;
          }
        }
        if (target == null) {
          target = UserPlaylist(id: nextId(), name: name);
          playlists.add(target);
          plChanges++;
        }
        final Object? oldPid = item['id'];
        if (oldPid != null) plMap['$oldPid'] = target.id;
        for (final int old in intList(item['songs'])) {
          final int? n = map[old];
          if (n != null && !target.songIds.contains(n)) {
            target.songIds.add(n);
            plChanges++;
          }
        }
        plDone++;
      }
    }

    // 片段：同一首、同一段的不重複加。
    final Object? rawClips = data['clips'];
    if (rawClips is List) {
      for (final Object? item in rawClips) {
        if (item is! Map) continue;
        final dynamic song = item['song'];
        final dynamic start = item['start'];
        final dynamic end = item['end'];
        if (song is! num || start is! num || end is! num) continue;
        final int? n = map[song.toInt()];
        final int s = start.toInt();
        final int e = end.toInt();
        if (n == null || s < 0 || e <= s) continue;
        SavedClip? same;
        for (final SavedClip c in clips) {
          if (c.songId == n && c.startMs == s && c.endMs == e) {
            same = c;
            break;
          }
        }
        final Object? oldCid = item['id'];
        if (same != null) {
          if (oldCid != null) clipMap['$oldCid'] = same.id;
          continue;
        }
        final SavedClip made = SavedClip(
          id: nextId(),
          songId: n,
          name: (item['name'] ?? '').toString(),
          startMs: s,
          endMs: e,
        );
        clips.add(made);
        if (oldCid != null) clipMap['$oldCid'] = made.id;
        clipsAdded++;
      }
    }

    // 自己輸入的歌詞：這首歌還沒有自己輸入的歌詞才加。
    final Object? rawLy = data['lyrics'];
    if (rawLy is Map) {
      for (final MapEntry<dynamic, dynamic> e in rawLy.entries) {
        final int? old = idOf(e.key);
        final int? n = old == null ? null : map[old];
        final Object? body = e.value;
        if (n == null || body is! String || body.trim().isEmpty) continue;
        final StoredLyrics? have = await LyricsStore.read(n);
        if (have != null && have.manual) continue;
        await LyricsStore.write(n, body, manual: true);
        lyricsAdded++;
      }
    }

    // 設定：語言、自動找歌詞、排序、淡入淡出。
    final Object? st = data['settings'];
    if (st is Map) {
      final Object? lang = st['lang'];
      if (lang is String && isKnownLang(lang)) {
        await settings.setLang(lang);
      }
      final Object? auto = st['lyrics_auto'];
      if (auto is bool) {
        await settings.setLyricsAuto(auto);
      }
      final Object? sortIdx = st['sort'];
      if (sortIdx is num &&
          sortIdx >= 0 &&
          sortIdx < SongSort.values.length) {
        setSort(SongSort.values[sortIdx.toInt()]);
      }
      final Object? fade = st['xfade'];
      if (fade is num) {
        await fx.setFade(fade.toInt());
      }
    }

    await _save();
    notifyListeners();
    return RestoreReport(
      RestoreStatus.ok,
      total: total,
      matched: map.length,
      playlists: plDone,
      favorites: favAdded,
      clips: clipsAdded,
      lyrics: lyricsAdded,
      plChanges: plChanges,
      songMap: map,
      playlistMap: plMap,
      clipMap: clipMap,
    );
  }

  // =====================================================================
  // 讀取手機裡的音樂
  // =====================================================================

  Future<void> loadLibrary({bool silent = false}) async {
    if (!silent) {
      loading = true;
      denied = false;
      error = null;
      notifyListeners();
    }
    try {
      // Android 13 以上用「音樂和音訊」權限，舊版本用儲存空間權限。
      // 背景重新整理（silent）只看目前的狀態，不跳出詢問（App 的畫面可能已經不在了）。
      PermissionStatus status =
          silent ? await Permission.audio.status : await Permission.audio.request();
      if (!status.isGranted) {
        status = silent ? await Permission.storage.status : await Permission.storage.request();
      }
      if (!status.isGranted) {
        loading = false;
        denied = true;
        notifyListeners();
        return;
      }
      final List<SongModel> all = await _query.querySongs(
        sortType: SongSortType.TITLE,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
      );
      final List<SongModel> raw =
          all.where((SongModel s) => (s.isMusic ?? true) && s.uri != null).toList();
      songs = raw.map(_withTitle).toList();
      _byId.clear();
      for (final SongModel s in songs) {
        _byId[s.id] = s;
        _known[s.id] = s;
      }
      _pruneTrash();
      _autoCuts();
      _rebuildDerived();
      unawaited(_noteNewSongs());
      loading = false;
      denied = false;
      error = null;
    } catch (e) {
      loading = false;
      error = '$e';
    }
    notifyListeners();
  }

  SongModel _withTitle(SongModel s) {
    final String? t = _titles[s.id];
    final String? ar = _artists[s.id];
    if (t == null && ar == null) return s;
    final Map<dynamic, dynamic> m = Map<dynamic, dynamic>.of(s.getMap);
    if (t != null) m['title'] = t;
    if (ar != null) m['artist'] = ar;
    return SongModel(m);
  }

  /// 編輯歌曲資訊：歌名、歌手、封面。空白的歌名／歌手＝還原成原本的；[cover] 是圖檔路徑，空字串＝拿掉自己選的封面，null＝不改。
  Future<void> editSong(SongModel s, {String? title, String? artist, String? cover}) async {
    final String oldTitle = s.title;
    final String oldArtist = s.artist ?? '';
    bool restore = false;
    if (title != null) {
      if (title.trim().isEmpty) {
        if (_titles.remove(s.id) != null) restore = true;
      } else {
        _titles[s.id] = title.trim();
      }
    }
    if (artist != null) {
      if (artist.trim().isEmpty) {
        if (_artists.remove(s.id) != null) restore = true;
      } else {
        _artists[s.id] = artist.trim();
      }
    }
    if (cover != null) {
      if (cover.isEmpty) {
        _covers.remove(s.id);
      } else {
        _covers[s.id] = cover;
      }
    }
    final SongModel n = _withTitle(s);
    if (!restore) {
      _noteSongEdit(oldTitle, oldArtist, n);
      songs = songs.map((SongModel e) => e.id == s.id ? n : e).toList();
      _byId[s.id] = n;
      _known[s.id] = n;
      if (current?.id == s.id) current = n;
      _rebuildDerived();
      _syncLog(s.id);
    }
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      Map<String, String> enc(Map<int, String> m) =>
          m.map((int k, String v) => MapEntry<String, String>('$k', v));
      await p.setString('song_titles', jsonEncode(enc(_titles)));
      await p.setString('song_artists', jsonEncode(enc(_artists)));
      await p.setString('song_covers', jsonEncode(enc(_covers)));
    } catch (_) {
      // 存不到就算了。
    }
    // 還原成原本的名字要重新讀歌庫才會變回來。
    if (restore) {
      await loadLibrary(silent: true);
      _syncLog(s.id);
    }
  }

  /// 改了歌名或歌手：記一則通知。
  void _noteSongEdit(String oldTitle, String oldArtist, SongModel n) {
    final String nt = n.title;
    final String na = n.artist ?? '';
    String who(String a) => (a.isEmpty || a == '<unknown>') ? trNow('unknown_artist') : a;
    if (nt != oldTitle) {
      ActivityLog.instance.add(
        ActKind.job,
        trNow('chg_song_title', <String, String>{'b': prettyName(nt)}),
        go: 'chg',
        steps: <String>['songTitle', oldTitle, nt, prettyName(oldTitle), prettyName(nt), '${n.id}'],
      );
    }
    if (na != oldArtist) {
      ActivityLog.instance.add(
        ActKind.job,
        trNow('chg_song_artist', <String, String>{'t': prettyName(nt)}),
        go: 'chg',
        steps: <String>['songArtist', oldArtist, na, who(oldArtist), who(na), '${n.id}'],
      );
    }
  }

  /// 歌名或歌手改了：歷史記錄裡的聽歌紀錄和「新歌」通知也換成新的名字。
  void _syncLog(int id) {
    final SongModel? n = _byId[id];
    if (n == null) return;
    final String who = n.artist ?? '';
    ActivityLog.instance.songRenamed(id, n.title, who == '<unknown>' ? '' : who, (ActEvent e) {
      final List<String> names = <String>[
        for (final int i in e.songIds.take(3))
          if (_byId[i] != null) prettyName(_byId[i]!.title),
      ];
      if (names.isEmpty) return e.text;
      if (_isMadeLabel(e.text)) return e.text; // 「新的剪輯」這類標題不跟著歌名變
      return e.songIds.length == 1
          ? trNow('act_new_song', <String, String>{'name': names.first})
          : trNow('act_new_songs', <String, String>{'n': '${e.songIds.length}', 'names': names.join(', ')});
    });
  }

  bool _isMadeLabel(String t) {
    for (final String k in <String>['act_made_clip', 'act_made_merge_song']) {
      if (t == trNow(k)) return true;
    }
    return false;
  }

  void setSort(SongSort mode) {
    sortMode = mode;
    _rebuildDerived();
    notifyListeners();
    unawaited(_save());
  }

  List<SongModel> _sortedBy(SongSort mode) {
    final List<SongModel> list = List<SongModel>.of(songs);
    switch (mode) {
      case SongSort.title:
        list.sort(
          (SongModel a, SongModel b) =>
              a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
      case SongSort.artist:
        list.sort((SongModel a, SongModel b) {
          final int c =
              artistOf(a).toLowerCase().compareTo(artistOf(b).toLowerCase());
          if (c != 0) return c;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
        break;
      case SongSort.added:
        list.sort(
          (SongModel a, SongModel b) => addedAt(b).compareTo(addedAt(a)),
        );
        break;
    }
    return list;
  }

  void _rebuildDerived() {
    sorted = _sortedBy(sortMode);
  }

  /// 用編號找歌（音樂庫裡或曾經播放過的都找得到）。
  SongModel? songById(int id) => _byId[id] ?? _known[id];

  // =====================================================================
  // 我的最愛、最近播放、最常播放、最近新增
  // =====================================================================

  List<SongModel> _mapIds(List<int> ids) {
    final List<SongModel> out = <SongModel>[];
    for (final int id in ids) {
      final SongModel? s = _byId[id];
      if (s != null) out.add(s);
    }
    return out;
  }

  List<SongModel> get favouriteSongs => _mapIds(_favOrder);

  List<SongModel> get recentSongs => _mapIds(_recent);

  List<SongModel> get mostPlayedSongs {
    final List<SongModel> list =
        songs.where((SongModel s) => (_counts[s.id] ?? 0) > 0).toList();
    list.sort(
      (SongModel a, SongModel b) =>
          (_counts[b.id] ?? 0).compareTo(_counts[a.id] ?? 0),
    );
    return list.length > 100 ? list.sublist(0, 100) : list;
  }

  List<SongModel> get recentlyAddedSongs {
    final List<SongModel> list = _sortedBy(SongSort.added);
    return list.length > 100 ? list.sublist(0, 100) : list;
  }

  bool isFav(int id) => _favSet.contains(id);

  void toggleFav(SongModel s) {
    if (s.id <= -1000) return; // radio / podcast: can't be a favourite song
    final bool nowFav;
    if (_favSet.remove(s.id)) {
      _favOrder.remove(s.id);
      nowFav = false;
    } else {
      _favSet.add(s.id);
      _favOrder.insert(0, s.id);
      nowFav = true;
    }
    notifyListeners();
    unawaited(_save());
    _noteCollect(nowFav ? ActKind.favOn : ActKind.favOff, <SongModel>[s]);
  }

  /// 「活動」的歷史記錄記一筆：自己整理音樂（加進或拿出我的最愛、加進歌單）。[list] 是歌單的名字。
  void _noteCollect(ActKind kind, List<SongModel> songs, {String list = ''}) {
    if (songs.isEmpty) return;
    final String one;
    final String many;
    if (kind == ActKind.favOn) {
      one = 'act_fav_add';
      many = 'act_fav_adds';
    } else if (kind == ActKind.favOff) {
      one = 'act_fav_rem';
      many = 'act_fav_rems';
    } else {
      one = 'act_pl_add';
      many = 'act_pl_adds';
    }
    ActivityLog.instance.add(
      kind,
      trNow(songs.length == 1 ? one : many, <String, String>{
        'name': songs.first.title,
        'n': '${songs.length}',
        'names': songs.take(3).map((SongModel s) => s.title).join(', '),
        'pl': list,
      }),
      names: <String>[for (final SongModel s in songs.take(300)) s.title],
      pl: kind == ActKind.plist ? list : null,
    );
  }

  /// 一次把很多首從我的最愛拿掉，回傳拿掉了幾首。
  int removeFavourites(List<SongModel> list) {
    final List<SongModel> gone = <SongModel>[];
    for (final SongModel s in list) {
      if (_favSet.remove(s.id)) {
        _favOrder.remove(s.id);
        gone.add(s);
      }
    }
    if (gone.isNotEmpty) {
      notifyListeners();
      unawaited(_save());
      _noteCollect(ActKind.favOff, gone);
    }
    return gone.length;
  }

  /// 一次把很多首加進我的最愛，回傳新加了幾首。
  int addFavourites(List<SongModel> list) {
    final List<SongModel> fresh = <SongModel>[];
    for (final SongModel s in list) {
      if (_favSet.add(s.id)) {
        _favOrder.insert(0, s.id);
        fresh.add(s);
      }
    }
    if (fresh.isNotEmpty) {
      notifyListeners();
      unawaited(_save());
      _noteCollect(ActKind.favOn, fresh);
    }
    return fresh.length;
  }

  PlayRecord? _onlineRec;
  Timer? _onlineTimer;
  int _onlineTickAt = 0;

  /// 電台／Podcast 不算音樂庫，但要記在歷史記錄裡：幾點開始、聽了多久（每 5 秒更新一次）。
  void _recordOnline(SongModel s) {
    final PlayRecord? cur = _onlineRec;
    if (cur != null && cur.songId == s.id) return;
    _listenSync(player.playing);
    _lastRecordedId = null;
    final String who = s.artist ?? '';
    _onlineRec = ActivityLog.instance.addOnlinePlay(
      s.id,
      s.title,
      who == '<unknown>' ? '' : who,
      media: s.isPodcast == true ? 1 : 2,
      uri: s.uri ?? '',
      startMs: player.position.inMilliseconds,
    );
    _onlineTickAt = DateTime.now().millisecondsSinceEpoch;
    _listenOn = player.playing;
    _onlineTimer ??= Timer.periodic(const Duration(seconds: 5), (Timer t) => _onlineTick());
  }

  bool _listenOn = false; // 上次對時的時候是不是正在播

  /// 把「聽了多久」算到現在：播放狀態一變就算一次，另外每 5 秒再算一次，所以暫停、換歌前的時間都不會漏掉。
  void _listenSync(bool nowPlaying) {
    final PlayRecord? r = _onlineRec;
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int dt = now - _onlineTickAt;
    final bool was = _listenOn;
    if (was == nowPlaying && dt < 500) return; // 太快了，先不算，之後一起算
    _onlineTickAt = now;
    _listenOn = nowPlaying;
    if (r == null || !was) return;
    if (dt > 0 && dt < 3600000) {
      ActivityLog.instance.touchPlay(r, dt);
    }
  }

  void _onlineTick() {
    final PlayRecord? r = _onlineRec;
    if (r == null) return;
    if (current?.id != r.songId) {
      _listenSync(player.playing);
      _onlineRec = null; // 換成別的了
      return;
    }
    _listenSync(player.playing);
  }

  void _recordPlay(SongModel s) {
    if (s.id <= -1000) {
      _recordOnline(s); // radio / podcast (online.dart): not part of the library
      return;
    }
    _listenSync(player.playing);
    if (_lastRecordedId == s.id && _onlineRec != null && _onlineRec!.songId == s.id) return;
    _lastRecordedId = s.id;
    final String who = s.artist ?? '';
    // 一邊記一邊更新「聽了多久」（和 Podcast、電台同一個計時器）。
    _onlineRec = ActivityLog.instance.addPlay(s.id, s.title, who == '<unknown>' ? '' : who);
    _onlineTickAt = DateTime.now().millisecondsSinceEpoch;
    _listenOn = player.playing;
    _onlineTimer ??= Timer.periodic(const Duration(seconds: 5), (Timer t) => _onlineTick());
    _counts[s.id] = (_counts[s.id] ?? 0) + 1;
    _recent.remove(s.id);
    _recent.insert(0, s.id);
    if (_recent.length > 100) {
      _recent.removeRange(100, _recent.length);
    }
    unawaited(_save());
  }

  // =====================================================================
  // 自訂播放清單
  // =====================================================================

  List<SongModel> songsOfPlaylist(UserPlaylist p) => _mapIds(p.songIds);

  UserPlaylist createPlaylist(String name) {
    final UserPlaylist p = UserPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
    );
    playlists.add(p);
    notifyListeners();
    unawaited(_save());
    return p;
  }

  /// 剪出來、合併出來的新歌自動放進的歌單。名字固定（不跟著語言變），換語言才不會多出新歌單。
  static const String kCutsPlaylistName = 'Clip & Merge';

  /// 舊版本用過的名字（「New Clips」、「My Clips」、英文「My cuts」和各語言的翻譯）：認得它們，已經建好的歌單才會接回來並改成新名字。
  static const List<String> _oldCutsNames = <String>[
    'New Clips', 'New Clip', 'My Clips', 'My cuts', 'Meine Schnitte', 'Mis recortes', 'Mes extraits', 'Potongan saya', 'マイカット',
    '내 컷', 'Meus cortes', 'Мои нарезки', '我的剪辑', '我的剪輯',
  ];

  /// 啟動時：如果還沒有「Clip & Merge」，就把第一個舊名字的歌單改成它。不合併、不刪除任何歌單。
  void _renameLegacyCuts() {
    for (final UserPlaylist p in playlists) {
      if (p.name == kCutsPlaylistName) return;
    }
    for (final UserPlaylist p in playlists) {
      if (_oldCutsNames.contains(p.name)) {
        // 這裡只改記憶體裡的名字：啟動讀檔還沒讀完，不能在這時存檔（會把還沒讀進來的東西存成空的）。
        // 下一次任何存檔都會一起存下新名字；沒存到的話，下次啟動再改一次就好。
        p.name = kCutsPlaylistName;
        return;
      }
    }
  }

  /// 放新歌的歌單：已經有就用它，只有舊名字就改名後用它，都沒有就建立一個。
  UserPlaylist cutsPlaylist() {
    for (final UserPlaylist p in playlists) {
      if (p.name == kCutsPlaylistName) return p;
    }
    for (final UserPlaylist p in playlists) {
      if (_oldCutsNames.contains(p.name)) {
        renamePlaylist(p, kCutsPlaylistName);
        return p;
      }
    }
    return createPlaylist(kCutsPlaylistName);
  }

  /// 在「Clip & Merge」歌單裡的歌：Songs 清單不顯示它們（歌單裡還在）。
  Set<int> get cutSongIds {
    final Set<int> out = <int>{};
    for (final UserPlaylist p in playlists) {
      if (p.name == kCutsPlaylistName) out.addAll(p.songIds);
    }
    return out;
  }

  /// 看檔案位置和名字，認得這首是不是 App 自己做出來的（剪輯、合併、錄音）。
  /// 舊版本做的歌有些沒放進「Clip & Merge」歌單，靠這個也能認出來。
  static final RegExp _madeHereName = RegExp(r'^(recording \d{4}-\d{2}-\d{2}|soundlight_\d{8})', caseSensitive: false);
  static bool looksMadeHere(SongModel s) {
    final String d = s.data.toLowerCase().replaceAll('\\', '/');
    if (d.contains('/my clip&merge/') || d.contains('/soundlight/recordings/')) return true;
    return _madeHereName.hasMatch(s.title.trim());
  }

  /// 這首是剪輯、合併或錄音做出來的嗎（只能在「Clip & Merge」看到）。
  bool isCutSong(SongModel s) => cutSongIds.contains(s.id) || looksMadeHere(s);

  /// 「歌曲」清單、搜尋、隨機播放用的歌：不含剪輯、合併、錄音做出來的。
  List<SongModel> get libraryOnly {
    final Set<int> cuts = cutSongIds;
    return songs.where((SongModel s) => !cuts.contains(s.id) && !looksMadeHere(s)).toList();
  }

  /// 「歌曲」清單實際顯示的歌（剪輯、合併、錄音做出來的不顯示）。
  /// 全選、合併、刪除都要用這份，才不會動到畫面上看不到的歌。
  List<SongModel> get visibleSongs {
    final Set<int> cuts = cutSongIds;
    return sorted.where((SongModel s) => !cuts.contains(s.id) && !looksMadeHere(s)).toList();
  }

  /// 把認得出來是自己做的歌（舊版本放漏的），安靜地補進「Clip & Merge」歌單。
  void _autoCuts() {
    final Set<int> have = cutSongIds;
    final List<SongModel> add = <SongModel>[
      for (final SongModel s in songs)
        if (looksMadeHere(s) && !have.contains(s.id)) s,
    ];
    if (add.isEmpty) return;
    addSongsToPlaylist(cutsPlaylist(), add, note: false);
  }

  /// 剪出來、合併出來的新歌，自動放進專屬歌單。
  void addToCutsPlaylist(SongModel s) {
    addSongsToPlaylist(cutsPlaylist(), <SongModel>[s], note: false); // 自動放的，不算自己整理（新歌另有通知）
  }

  void renamePlaylist(UserPlaylist p, String name) {
    final String n = name.trim();
    if (n.isEmpty) return;
    p.name = n;
    notifyListeners();
    unawaited(_save());
  }

  void deletePlaylist(UserPlaylist p) {
    playlists.remove(p);
    notifyListeners();
    unawaited(_save());
  }

  /// 一次加很多首，回傳新加了幾首（本來就在清單裡的不重複加）。[note] 是 true 的時候，
  /// 會在「活動」的歷史記錄記一筆「加進哪個歌單」。
  int addSongsToPlaylist(UserPlaylist p, List<SongModel> list, {bool note = true}) {
    final List<SongModel> fresh = <SongModel>[];
    for (final SongModel s in list) {
      if (!p.songIds.contains(s.id)) {
        p.songIds.add(s.id);
        fresh.add(s);
      }
    }
    if (fresh.isNotEmpty) {
      notifyListeners();
      unawaited(_save());
      if (note) _noteCollect(ActKind.plist, fresh, list: p.name);
    }
    return fresh.length;
  }

  void removeFromPlaylist(UserPlaylist p, SongModel s) {
    p.songIds.remove(s.id);
    notifyListeners();
    unawaited(_save());
  }

  void removeSongsFromPlaylist(UserPlaylist p, List<SongModel> list) {
    for (final SongModel s in list) {
      p.songIds.remove(s.id);
    }
    notifyListeners();
    unawaited(_save());
  }

  // =====================================================================
  // 片段（存下來的「第幾秒到第幾秒」）
  // =====================================================================

  /// 免費版最多留幾個片段。
  static const int kFreeClipKeep = 2;

  /// 免費版再存一個片段時會被取代的那一個（最舊的）；還沒滿就是 null。
  SavedClip? get freeClip {
    final List<SavedClip> f = <SavedClip>[for (final SavedClip c in clips) if (c.free) c];
    return f.length >= kFreeClipKeep ? f.last : null;
  }

  /// 存一個片段。[free] 是 true（免費版）的時候，只留一個：新的存進來，前一個免費片段就被取代；
  /// VIP 存的片段（不是 free）不會被動到。
  SavedClip addClip({
    required int songId,
    required String name,
    required int startMs,
    required int endMs,
    bool free = false,
  }) {
    if (free) {
      int kept = 0;
      clips.removeWhere((SavedClip e) {
        if (!e.free) return false;
        kept++;
        return kept > kFreeClipKeep - 1;
      });
    }
    final SavedClip c = SavedClip(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      songId: songId,
      name: name.trim(),
      startMs: startMs,
      endMs: endMs,
      free: free,
    );
    clips.insert(0, c);
    notifyListeners();
    unawaited(_save());
    // 先在背景把這一段轉成音檔，之後匯出、當鬧鐘或鈴聲都馬上可以用。
    unawaited(prepareClip(c));
    return c;
  }

  void renameClip(SavedClip c, String name) {
    final String n = name.trim();
    if (n.isEmpty) return;
    c.name = n;
    notifyListeners();
    unawaited(_save());
  }

  /// 在背景把片段轉成音檔（已經轉過就很快）。回傳檔案路徑，失敗是 null。
  Future<String?> prepareClip(SavedClip c) => nativeTools.renderClip(
        clipId: c.id,
        songId: c.songId,
        startMs: c.startMs,
        endMs: c.endMs,
      );

  void deleteClip(SavedClip c) {
    unawaited(nativeTools.deleteClipFile(c.id));
    clips.remove(c);
    notifyListeners();
    unawaited(_save());
  }

  // =====================================================================
  // 刪除歌曲 → 「最近刪除」（系統垃圾桶，大約 30 天後手機自己清掉）
  // =====================================================================

  /// 把歌移到垃圾桶。系統會先跳出確認視窗；使用者按「允許」才會真的移動。
  /// 成功時，音樂庫和播放佇列會一起更新。
  Future<MediaOutcome> trashSongs(List<SongModel> list) async {
    if (!kNativeEnabled || list.isEmpty) return MediaOutcome.error;
    final List<int> ids = <int>[for (final SongModel s in list) s.id];
    final MediaOutcome r = await nativeTools.trash(ids);
    if (r != MediaOutcome.ok) return r;
    final int now = DateTime.now().millisecondsSinceEpoch;
    for (final SongModel s in list) {
      trashed.removeWhere((TrashedSong t) => t.id == s.id);
      final String a = s.artist ?? '';
      trashed.insert(
        0,
        TrashedSong(
          id: s.id,
          title: s.title,
          artist: a == '<unknown>' ? '' : a,
          durationMs: durationMs(s),
          at: now,
        ),
      );
      _gone.add(s.id);
    }
    ActivityLog.instance.add(
      ActKind.deleted,
      list.length == 1
          ? trNow('act_deleted', <String, String>{'name': list.first.title})
          : trNow('act_deleted_n', <String, String>{'n': '${list.length}'}),
    );
    // 正在播的那首被刪了：馬上換下一首（沒有下一首就暫停）。
    final QEntry? cur = currentEntry;
    if (cur != null && _gone.contains(cur.songId)) {
      if (player.hasNext) {
        next();
      } else {
        unawaited(player.pause());
      }
    }
    _purgeGone();
    notifyListeners();
    unawaited(_save());
    await loadLibrary(silent: true);
    return MediaOutcome.ok;
  }

  /// 有新歌放進手機（下載、複製進來）就記一則通知。做歌／合併進行中的不記（做好時另外會有通知）。
  Future<void> _noteNewSongs() async {
    final List<int> fresh = await ActivityLog.instance.noteLibrary(<int>[for (final SongModel s in songs) s.id]);
    if (fresh.isEmpty || BgJobs.instance.any) return;
    final List<String> names = <String>[
      for (final int i in fresh.take(3))
        if (_byId[i] != null) _byId[i]!.title,
    ];
    if (names.isEmpty) return;
    for (int i = 0; i < names.length; i++) {
      names[i] = prettyName(names[i]);
    }
    final String? made = fresh.length == 1 ? ActivityLog.instance.takeMade(video: false) : null;
    ActivityLog.instance.add(
      ActKind.added,
      made != null
          ? '${trNow(made)}: ${names.first}'
          : fresh.length == 1
          ? trNow('act_new_song', <String, String>{'name': names.first})
          : trNow('act_new_songs', <String, String>{'n': '${fresh.length}', 'names': names.join(', ')}),
      songIds: fresh.take(20).toList(),
    );
  }

  /// 從垃圾桶還原。
  Future<MediaOutcome> restoreTrashed(List<TrashedSong> list) async {
    if (!kNativeEnabled || list.isEmpty) return MediaOutcome.error;
    final List<int> ids = <int>[for (final TrashedSong t in list) t.id];
    final MediaOutcome r = await nativeTools.restore(ids);
    if (r != MediaOutcome.ok) return r;
    final Set<int> done = ids.toSet();
    trashed.removeWhere((TrashedSong t) => done.contains(t.id));
    _gone.removeAll(done);
    notifyListeners();
    unawaited(_save());
    await loadLibrary(silent: true);
    return MediaOutcome.ok;
  }

  /// 永久刪除（不能復原）。
  Future<MediaOutcome> deleteTrashedForever(List<TrashedSong> list) async {
    if (!kNativeEnabled || list.isEmpty) return MediaOutcome.error;
    final List<int> ids = <int>[for (final TrashedSong t in list) t.id];
    final MediaOutcome r = await nativeTools.deleteForever(ids);
    if (r != MediaOutcome.ok) return r;
    final Set<int> done = ids.toSet();
    trashed.removeWhere((TrashedSong t) => done.contains(t.id));
    notifyListeners();
    unawaited(_save());
    return MediaOutcome.ok;
  }

  /// 把已經刪掉的歌從播放佇列拿掉（正在播的那一格拿不掉，等換歌之後再拿）。
  void _purgeGone() {
    if (_gone.isEmpty) return;
    bool changed = false;
    for (int i = _q.entries.length - 1; i >= 0; i--) {
      if (_gone.contains(_q.entries[i].songId) && _q.removeAt(i)) {
        changed = true;
      }
    }
    if (changed) _changed();
  }

  /// 紀錄裡已經不在垃圾桶的拿掉：回到音樂庫的（被別的 App 還原了），
  /// 和超過 30 天的（手機已經清掉了）。
  void _pruneTrash() {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int before = trashed.length;
    trashed.removeWhere(
      (TrashedSong t) => t.daysLeft(now) <= 0 || _byId.containsKey(t.id),
    );
    if (trashed.length != before) unawaited(_save());
    // 已經回到音樂庫的歌，不再當成「已刪除」（例如被別的 App 還原了）。
    _gone.removeWhere(_byId.containsKey);
  }

  // =====================================================================
  // 播放佇列（誰排在第幾個，由 queue_model.dart 決定；這裡負責讓播放器照做）
  // =====================================================================

  QEntry? get currentEntry {
    final int i = _q.curIndex;
    if (i < 0 || i >= _q.entries.length) return null;
    return _q.entries[i];
  }

  /// 還沒播的部分（不含現在這首），照真正會播的順序。
  List<QEntry> get upcoming => _q.upcoming();

  /// 待播清單：使用者按「播放下一首」排進來、還沒播的歌（照順序）。
  List<QEntry> get queuedUp => _q.upcomingUser();

  /// 待播清單播完之後，會接著播的原本清單（還沒播的部分，照順序）。
  List<QEntry> get restUp => _q.upcomingContext();

  bool get hasQueue => _src != null && _q.entries.isNotEmpty;

  /// 現在這格是片段時，播放器的時間要加上這個數字才是歌曲本身的時間。
  int get positionOffsetMs {
    final QEntry? e = currentEntry;
    if (e != null && e.isClip) return e.clipStartMs;
    return 0;
  }

  /// 現在這首要顯示的標題（如果是片段，就用片段的名字）。
  String get currentTitle {
    final SongModel? s = current;
    if (s == null) return '';
    final QEntry? e = currentEntry;
    if (e != null && e.songId == s.id) return entryTitle(e);
    return s.title;
  }

  /// 佇列裡一格要顯示的標題（片段用片段的名字）。
  String entryTitle(QEntry e) {
    if (e.isClip && e.label.isNotEmpty) return e.label;
    final SongModel? s = songById(e.songId);
    return s == null ? '' : s.title;
  }

  void _remember(List<SongModel> list) {
    for (final SongModel s in list) {
      if (s.uri != null) _known[s.id] = s;
    }
  }

  /// 讓所有「排隊」的工作一個接一個做，不會互相打架。
  Future<void> _enqueue(Future<void> Function() job) {
    final Future<void> next = _chain.then((_) async {
      try {
        await job();
      } catch (_) {
        // 一個工作失敗，不要讓後面的工作也跟著卡住。
      }
    });
    _chain = next;
    return next;
  }

  void _changed() {
    _userCmds++;
    notifyListeners();
    unawaited(_enqueue(_syncNow));
  }

  int _uidOfTag(MediaItem tag) {
    final Map<String, dynamic>? ex = tag.extras;
    if (ex == null) return -1;
    final dynamic raw = ex['uid'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return -1;
  }

  AudioSource _buildSource(QEntry e) {
    final SongModel s = _known[e.songId]!;
    final bool clip = e.isClip;
    final String? rawArtist = s.artist;
    final bool noArtist = rawArtist == null || rawArtist.isEmpty || rawArtist == '<unknown>';
    String shownArtist = artistOf(s);
    if (noArtist) {
      final String na = nextAlarmLabel();
      shownArtist = na.isEmpty ? 'SoundLife' : 'SoundLife · $na';
    }
    Uri? art = WaveArt.forSong(s.id);
    final String? myCover = _covers[s.id];
    if (myCover != null && myCover.isNotEmpty) {
      try {
        if (File(myCover).existsSync()) art = Uri.file(myCover);
      } catch (_) {
        // 讀不到自己選的封面就用預設的圖。
      }
    }
    final MediaItem tag = MediaItem(
      id: s.id.toString(),
      title: (clip && e.label.isNotEmpty) ? e.label : s.title,
      artist: shownArtist,
      album: clip ? s.title : s.album,
      artUri: art,
      extras: <String, dynamic>{'uid': e.uid},
    );
    final UriAudioSource base = AudioSource.uri(Uri.parse(s.uri!), tag: tag);
    if (!clip) return base;
    return ClippingAudioSource(
      child: base,
      start: Duration(milliseconds: e.clipStartMs),
      end: Duration(milliseconds: e.clipEndMs),
      tag: tag,
    );
  }

  List<int> _haveUids(ConcatenatingAudioSource src) {
    final List<int> out = <int>[];
    for (final AudioSource c in src.children) {
      int uid = -1;
      if (c is IndexedAudioSource) {
        final Object? tag = c.tag;
        if (tag is MediaItem) uid = _uidOfTag(tag);
      }
      out.add(uid);
    }
    return out;
  }

  /// 讓播放器裡的清單跟佇列模型一模一樣。
  /// 做法是「比較再補差異」，所以重複執行也不會有問題。
  Future<void> _syncNow() async {
    final ConcatenatingAudioSource? src = _src;
    if (src == null) return;

    // 找不到資料的歌（不應該發生）先從模型拿掉，免得卡住。
    for (int i = _q.entries.length - 1; i >= 0; i--) {
      final QEntry e = _q.entries[i];
      if (e.uid == _q.curUid) continue;
      final SongModel? s = _known[e.songId];
      if (s == null || s.uri == null) {
        _q.entries.removeAt(i);
      }
    }

    final List<QEntry> want = List<QEntry>.of(_q.entries);
    final Set<int> wantSet = <int>{};
    for (final QEntry e in want) {
      wantSet.add(e.uid);
    }
    final List<int> have = _haveUids(src);
    int nRemove = 0;
    int nMove = 0;
    int nInsert = 0;

    // 第一步：把不需要的都移除（連續的一次移除）。
    int i = have.length - 1;
    while (i >= 0) {
      if (wantSet.contains(have[i])) {
        i -= 1;
        continue;
      }
      int j = i;
      while (j - 1 >= 0 && !wantSet.contains(have[j - 1])) {
        j -= 1;
      }
      nRemove += i + 1 - j;
      await src.removeRange(j, i + 1);
      have.removeRange(j, i + 1);
      i = j - 1;
    }

    // 如果要大搬風（例如幾百首重新隨機），而且正在播的在前面不動的那一段，
    // 就把後面整段砍掉再一次補回去，比一首一首搬快很多。
    // 但如果只是插進幾首（後面的順序都沒變），就直接插入，不要砍掉重建。
    int p = 0;
    while (p < have.length && p < want.length && have[p] == want[p].uid) {
      p += 1;
    }
    final int curAt = have.indexOf(_q.curUid);
    bool tailInOrder = true;
    int wi = p;
    for (int hi = p; hi < have.length; hi++) {
      while (wi < want.length && want[wi].uid != have[hi]) {
        wi += 1;
      }
      if (wi >= want.length) {
        tailInOrder = false;
        break;
      }
      wi += 1;
    }
    if (!tailInOrder &&
        p < have.length &&
        have.length - p > 40 &&
        curAt >= 0 &&
        curAt < p) {
      nRemove += have.length - p;
      await src.removeRange(p, have.length);
      have.removeRange(p, have.length);
    }

    // 第二步：照順序一格一格補齊（搬動或插入）。
    final Set<int> haveSet = <int>{};
    haveSet.addAll(have);
    int idx = 0;
    while (idx < want.length) {
      final QEntry w = want[idx];
      if (idx < have.length && have[idx] == w.uid) {
        idx += 1;
        continue;
      }
      if (haveSet.contains(w.uid)) {
        int found = -1;
        for (int k = idx + 1; k < have.length; k++) {
          if (have[k] == w.uid) {
            found = k;
            break;
          }
        }
        if (found < 0) break;
        nMove += 1;
        await src.move(found, idx);
        final int moved = have.removeAt(found);
        have.insert(idx, moved);
        idx += 1;
        continue;
      }
      // 整排都還沒進播放器的，一次插入。
      final List<AudioSource> fresh = <AudioSource>[];
      final List<int> freshUids = <int>[];
      int k = idx;
      while (k < want.length && !haveSet.contains(want[k].uid)) {
        fresh.add(_buildSource(want[k]));
        freshUids.add(want[k].uid);
        k += 1;
      }
      nInsert += fresh.length;
      await src.insertAll(idx, fresh);
      have.insertAll(idx, freshUids);
      haveSet.addAll(freshUids);
      idx += fresh.length;
    }

    // 保險：如果還有多的，砍掉。
    if (have.length > want.length) {
      nRemove += have.length - want.length;
      await src.removeRange(want.length, have.length);
    }
    if (nRemove + nMove + nInsert > 0) {
    }
  }

  // ---------------------------------------------------------------
  // Podcast：記住每一集聽到哪裡，下次接著聽（音樂不記）
  // ---------------------------------------------------------------

  final Map<int, int> _podPos = <int, int>{};
  bool _podHooked = false;
  int _podTick = 0;
  int _podSaved = 0;
  int _podSwitchAt = 0;

  void _hookPodPos() {
    if (_podHooked) return;
    _podHooked = true;
    player.positionStream.listen(_onPodPos);
    player.playingStream.listen((bool playing) {
      if (!playing) unawaited(_savePodPos());
    });
  }

  // 「剪成新歌」做出來的歌（免費版最多同時留 2 首；刪掉就空出一個名額）。
  final Set<int> _clipSongs = <int>{};

  /// 現在還在手機裡的「剪成新歌」的歌有幾首。
  int get clipSongCount => _clipSongs.where(_byId.containsKey).length;

  void noteClipSong(int id) {
    _clipSongs.add(id);
    unawaited(_saveClipSongs());
  }

  // 正在背景製作、還沒存好的「剪成新歌」：也要算進免費版的名額，不然連按幾次就超過了。
  int _clipPending = 0;
  int get clipSongsInProgress => _clipPending;
  void clipJobBegan() => _clipPending++;
  void clipJobEnded() {
    if (_clipPending > 0) _clipPending--;
  }

  Future<void> _saveClipSongs() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('clip_songs', jsonEncode(_clipSongs.toList()));
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> _loadClipSongs() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final Object? t = jsonDecode(p.getString('clip_songs') ?? '[]');
      if (t is List) {
        for (final Object? v in t) {
          if (v is num) _clipSongs.add(v.toInt());
        }
      }
    } catch (_) {
      // 壞掉就當作沒記過。
    }
  }

  Future<void> _loadPodPos() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final Object? t = jsonDecode(p.getString('pod_pos') ?? '{}');
      if (t is Map) {
        t.forEach((Object? k, Object? v) {
          final int? id = int.tryParse('$k');
          if (id != null && v is num) _podPos[id] = v.toInt();
        });
      }
    } catch (_) {
      // 壞掉就當作沒記過。
    }
  }

  Future<void> _savePodPos() async {
    try {
      while (_podPos.length > 200) {
        _podPos.remove(_podPos.keys.first); // 最久沒聽的先忘掉
      }
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'pod_pos',
        jsonEncode(_podPos.map((int k, int v) => MapEntry<String, int>('$k', v))),
      );
    } catch (_) {
      // 存不到就算了。
    }
  }

  void _onPodPos(Duration pos) {
    final SongModel? s = current;
    if (s == null || s.isPodcast != true) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    // 剛換集的幾秒不記（位置還是上一集的）。
    if (now - _podSwitchAt < 3000 || now - _podTick < 4000) return;
    _podTick = now;
    final int dur = player.duration?.inMilliseconds ?? 0;
    final int ms = pos.inMilliseconds;
    if (dur > 0 && ms > dur - 30000) {
      // 聽完了：下次從頭開始。
      if (_podPos.remove(s.id) != null) unawaited(_savePodPos());
      return;
    }
    if (ms < 5000) return;
    _podPos.remove(s.id);
    _podPos[s.id] = ms;
    if (now - _podSaved > 15000) {
      _podSaved = now;
      unawaited(_savePodPos());
    }
  }

  /// 換到一首歌：如果是 Podcast 而且以前聽過一半，就接著聽。
  void _podSwitched(SongModel song) {
    _podSwitchAt = DateTime.now().millisecondsSinceEpoch;
    if (song.isPodcast != true) return;
    _hookPodPos();
    final int? at = _podPos[song.id];
    if (at == null || at < 10000) return;
    unawaited(() async {
      try {
        await player.seek(Duration(milliseconds: at));
      } catch (_) {
        // 跳不過去就從頭聽。
      }
    }());
  }

  void _onSequence(SequenceState? state) {
    _seqLen = state?.sequence.length ?? 0;
    _seqIndex = state?.currentIndex ?? -1;
    final Object? tag = state?.currentSource?.tag;
    if (tag is! MediaItem) return;
    final int? songId = int.tryParse(tag.id);
    if (songId == null) return;
    final int uid = _uidOfTag(tag);
    if (uid < 0 || _q.indexOfUid(uid) < 0) return;
    final SongModel? song = _known[songId];
    if (song == null) return;
    if (_guardSeq == _startSeq && uid == _guardUid) _guardSeen = true;
    if (_q.curUid == uid && current?.id == song.id) return;
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_checkFalseSkip(uid, song, nowMs)) return;
    final SongModel? before = current;
    final bool byCmd = _userCmds != _cmdsSeenBySeq;
    _cmdsSeenBySeq = _userCmds;
    _prevSong = before;
    _handoffIdx = -2;
    playLog.add('track: ${before?.id} (${before?.fileExtension}) -> ${song.id} (${song.fileExtension}) by=${byCmd ? 'cmd' : 'auto'}');
    _q.curUid = uid;
    current = song;
    _podSwitched(song);
    if (_gone.isNotEmpty) _purgeGone();
    final AbSegment? seg = segment;
    if (seg != null && seg.uid != uid) {
      _dropSegment();
    }
    final QEntry? e = currentEntry;
    if (e == null || !e.isClip) {
      _recordPlay(song);
    }
    notifyListeners();
  }

  /// 剛點的歌載入好、開始播放沒多久，播放器沒有任何指令就自己跳到別首：
  /// 重新載入一次（只補救一次）。補救之後還是一樣，就告訴使用者這個檔案有問題。
  /// 回傳 true＝這次換歌是不正常的，呼叫的人不要把它當成現在這首。
  bool _checkFalseSkip(int newUid, SongModel moved, int nowMs) {
    final bool bad = looksLikeFalseSkip(
      armed: _guardSeq == _startSeq,
      targetSeen: _guardSeen,
      okAtMs: _guardOkAt,
      nowMs: nowMs,
      prevUid: _q.curUid,
      newUid: newUid,
      targetUid: _guardUid,
      cmdsNow: _userCmds,
      cmdsAtArm: _guardCmds,
      songMs: _guardSongMs,
      speed: player.speed,
      playing: player.playing,
    );
    if (!bad) return false;
    final int at = _q.indexOfUid(_guardUid);
    if (at < 0) return false;
    final SongModel? target = _known[_q.entries[at].songId];
    final String name = target?.title ?? '';
    if (_guardTries >= 1) {
      // 重新載入過了還是一開始就結束：這個檔案本身有問題，照播放器的決定繼續播下一首。
      _guardSeq = -1;
      noteFail(trNow('play_ends_early', <String, String>{'name': name}));
      return false;
    }
    unawaited(player.pause());
    unawaited(_startFromModel(at, retry: true, recovered: true));
    return true;
  }

  /// 開始看守這一次載入（片段、電台、Podcast、不知道長度的歌不看守）。
  void _armGuard(int seq, QEntry target, bool recovered) {
    final SongModel? s = _known[target.songId];
    final int ms = s?.duration ?? -1;
    final bool watch = !target.isClip && target.songId >= 0 && ms > 0;
    _guardSeq = watch ? seq : -1;
    _guardUid = target.uid;
    _guardCmds = _userCmds;
    _guardOkAt = 0;
    _guardSeen = false;
    _guardTries = recovered ? 1 : 0;
    _guardSongMs = ms;
  }

  /// 以 list 當作播放佇列，從第 index 首開始播。
  /// shuffle 為 null 代表維持目前的隨機設定。
  Future<bool> playQueue(
    List<SongModel> list,
    int index, {
    bool? shuffle,
  }) async {
    if (list.isEmpty || index < 0 || index >= list.length) return false;
    final String shown = current?.title ?? '-';
    if (shuffle != null) {
      shuffleOn = shuffle;
    }
    _remember(list);
    final List<int> ids = <int>[];
    for (final SongModel s in list) {
      ids.add(s.id);
    }
    final int start = _q.resetSongs(ids, index, shuffleOn, _rnd);
    return _startFromModel(start);
  }

  /// 播放一串片段，從第 index 個開始。
  Future<bool> playClips(List<SavedClip> list, int index) async {
    if (list.isEmpty || index < 0 || index >= list.length) return false;
    final List<QEntry> entries = <QEntry>[];
    for (int i = 0; i < list.length; i++) {
      final QEntry? e = _clipEntry(list[i], kKindContext, i);
      if (e != null) entries.add(e);
    }
    if (entries.isEmpty) return false;
    int start = 0;
    for (int i = 0; i < entries.length; i++) {
      if (entries[i].rank == index) {
        start = i;
        break;
      }
    }
    _q.resetWith(entries, start);
    return _startFromModel(start);
  }

  QEntry? _clipEntry(SavedClip c, int kind, int rank) {
    if (_gone.contains(c.songId)) return null;
    final SongModel? s = songById(c.songId);
    if (s == null || s.uri == null) return null;
    _known[s.id] = s;
    return _q.make(
      s.id,
      kind: kind,
      rank: rank,
      clipStartMs: c.startMs,
      clipEndMs: c.endMs,
      label: c.name,
    );
  }

  Future<bool> _startFromModel(
    int start, {
    bool retry = false,
    bool recovered = false,
    int startMs = 0,
    bool autoPlay = true,
  }) async {
    _dropSegment();
    notifyListeners();
    // 現在就把清單拍下來：排隊的工作可能晚一點才輪到，這時模型可能又被改了。
    final List<QEntry> snapshot = List<QEntry>.of(_q.entries);
    if (start < 0 || start >= snapshot.length) return false;
    final QEntry target = snapshot[start];
    // 網路電台／Podcast 連線可能比較慢，多等一下；本機的歌 25 秒沒好就算失敗。
    final Duration loadLimit = Duration(seconds: target.songId < 0 ? 45 : 25);
    final int seq = ++_startSeq;
    _armGuard(seq, target, recovered);
    final int askedAt = DateTime.now().millisecondsSinceEpoch;
    bool ok = false;
    playLog.add('load: song=${target.songId} index=$start of ${snapshot.length} retry=$retry recovered=$recovered');
    _loadsInFlight++;
    _loadStartedAt = askedAt;
    try {
    await _enqueue(() async {
      final int waited = DateTime.now().millisecondsSinceEpoch - askedAt;
      ConcatenatingAudioSource? loaded;
      for (int attempt = 1; attempt <= 2 && loaded == null; attempt++) {
        try {
          final List<AudioSource> children = <AudioSource>[];
          for (final QEntry e in snapshot) {
            children.add(_buildSource(e));
          }
          final ConcatenatingAudioSource src =
              ConcatenatingAudioSource(children: children);
          _src = src;
          await player
              .setAudioSource(src, initialIndex: start)
              .timeout(loadLimit);
          loaded = src;
        } catch (e) {
          playLog.add('load attempt $attempt failed (song=${target.songId}): $e');
          if (attempt == 1) {
            final SongModel? bad = _known[target.songId];
            if (bad != null) unawaited(playLog.addSongInfo(bad));
            await Future<void>.delayed(const Duration(milliseconds: 400));
          }
        }
      }
      final ConcatenatingAudioSource? done = loaded;
      if (done == null) {
        playLog.add('load failed twice (song=${target.songId}): shown as not playing');
        // 兩次都載不起來：畫面如實顯示「點的那一首、沒在播」，再按 ▶ 會重新載入。
        if (seq == _startSeq) {
          final SongModel? s = _known[target.songId];
          if (s != null) current = s;
          notifyListeners();
        }
        return;
      }
      ok = true;
      // 確認播放器真的停在要播的那一首；不是的話就跳過去。
      final int want = _haveUids(done).indexOf(target.uid);
      final int? at = player.currentIndex;
      if (want >= 0 && at != want) {
        try {
          await player.seek(Duration.zero, index: want);
        } catch (e) {
        }
      }
      if (startMs > 1000) {
        try {
          await player.seek(Duration(milliseconds: startMs));
        } catch (e) {
          playLog.add('seek after load failed: $e');
        }
      }
      if (_guardSeq == seq) _guardOkAt = DateTime.now().millisecondsSinceEpoch;
      playLog.add('load ok (song=${target.songId}) autoPlay=$autoPlay');
      if (autoPlay) unawaited(player.play());
    });
    } finally {
      _loadsInFlight--;
    }
    if (ok) _watchStart(seq, target, retry);
    unawaited(_save());
    return ok;
  }

  /// 點歌後幾秒再看一眼：畫面還停在別首、或播放器是空的，就重新載入一次（只補救一次）。
  void _watchStart(int seq, QEntry target, bool retried) {
    Timer(const Duration(seconds: 3), () {
      if (seq != _startSeq) return; // 之後又點了別首
      if (_q.curUid != target.uid) return; // 已經換到別格了（跳下一首、佇列被改…）
      final ProcessingState ps = player.processingState;
      if (ps == ProcessingState.loading || ps == ProcessingState.buffering) {
        return;
      }
      final bool shown = current?.id == target.songId;
      if (shown && ps != ProcessingState.idle) return; // 一切正常
      if (retried) return;
      final int at = _q.curIndex;
      if (at >= 0) unawaited(_startFromModel(at, retry: true));
    });
  }

  /// 接在「現在這首」後面播（連按好幾次，會依序排成下一首、下下一首…）。
  /// 回傳實際排進去幾首；佇列是空的就直接開始播。
  Future<int> playNext(List<SongModel> list) async {
    if (list.isEmpty) return 0;
    _remember(list);
    if (!hasQueue) {
      final bool ok = await playQueue(list, 0);
      return ok ? list.length : 0;
    }
    final List<QEntry> es = <QEntry>[];
    for (final SongModel s in list) {
      es.add(_q.make(s.id, kind: kKindNext));
    }
    _q.insertNextMany(es);
    _afterAdd();
    return es.length;
  }

  Future<int> playClipsNext(List<SavedClip> list) async {
    final List<QEntry> es = <QEntry>[];
    for (int i = 0; i < list.length; i++) {
      final QEntry? e = _clipEntry(list[i], kKindNext, i);
      if (e != null) es.add(e);
    }
    if (es.isEmpty) return 0;
    if (!hasQueue) {
      final bool ok = await playClips(list, 0);
      return ok ? es.length : 0;
    }
    _q.insertNextMany(es);
    _afterAdd();
    return es.length;
  }

  void _afterAdd() {
    _changed();
    // 如果整份清單已經播完，新加的歌要接著播。
    unawaited(_enqueue(() async {
      if (player.processingState == ProcessingState.completed &&
          player.hasNext) {
        _userCmds++;
        await player.seekToNext();
        unawaited(player.play());
      }
    }));
  }

  /// 清掉所有還沒播的，回傳清掉幾首。
  int clearUpcoming() {
    final int n = _q.clearUpcoming();
    if (n > 0) _changed();
    return n;
  }

  /// 從佇列移除某一格（用那一格的 uid 找）。正在播的那一格不能移除。
  void removeEntry(int uid) {
    final int idx = _q.indexOfUid(uid);
    if (idx < 0) return;
    if (_q.removeAt(idx)) {
      _changed();
    }
  }

  /// 把待播清單的第 from 首搬到第 to 首的位置（都從 0 算起）。
  void moveQueued(int from, int to) {
    if (from == to) return;
    final int a = _q.userSlot(from);
    final int b = _q.userSlot(to);
    if (a < 0 || b < 0) return;
    if (_q.move(a, b)) {
      _changed();
    }
  }

  /// 清空待播清單（原本清單的歌不動），回傳清掉幾首。
  int clearQueued() {
    final int n = _q.clearUpcomingUser();
    if (n > 0) _changed();
    return n;
  }

  /// 跳去播佇列裡的某一格（用那一格的 uid 找）。
  Future<void> jumpToEntry(int uid) {
    _userCmds++;
    return _enqueue(() async {
      await _syncNow();
      final int idx = _q.indexOfUid(uid);
      if (idx < 0) return;
      await player.seek(Duration.zero, index: idx);
      unawaited(player.play());
    });
  }

  /// 強制停止：停下播放、清掉待播清單，「現在播放」就消失了（通知頁的 Clear all 用）。
  Future<void> forceStop() async {
    _userCmds++;
    try {
      await player.pause();
      await player.stop();
    } catch (_) {
      // 停不下來也繼續清畫面。
    }
    _q.entries.clear();
    _q.curUid = -1;
    current = null;
    notifyListeners();
  }

  void togglePlay() {
    final bool empty = player.processingState == ProcessingState.idle;
    if (empty && _q.entries.isNotEmpty && _q.curIndex >= 0) {
      // 播放器是空的（例如上次載入失敗）：重新載入現在這一首再播。
      unawaited(_startFromModel(_q.curIndex, retry: true));
      return;
    }
    if (player.playing) {
      unawaited(player.pause());
    } else {
      unawaited(player.play());
    }
  }

  void next() {
    _userCmds++;
    unawaited(_skip(1));
  }

  void previous() {
    _userCmds++;
    if (player.position.inSeconds > 3) {
      unawaited(player.seek(Duration.zero));
    } else if (player.loopMode == LoopMode.one) {
      unawaited(_skip(-1));
    } else if (!player.hasPrevious) {
      unawaited(player.seek(Duration.zero));
    } else {
      unawaited(player.seekToPrevious());
    }
  }

  /// 手動按「下一首／上一首」。單曲循環（LoopMode.one）的時候，播放器會把「下一首」
  /// 當成同一首，所以這裡自己算要去哪一首：單曲循環也要能換歌（到頭尾會接到另一端）。
  Future<void> _skip(int step) async {
    if (player.loopMode != LoopMode.one || _seqLen <= 1 || _seqIndex < 0) {
      if (step > 0) {
        await player.seekToNext();
      } else {
        await player.seekToPrevious();
      }
      return;
    }
    final int to = (_seqIndex + step + _seqLen) % _seqLen;
    await player.seek(Duration.zero, index: to);
  }

  void toggleShuffle() {
    shuffleOn = !shuffleOn;
    _q.reorderUpcoming(shuffleOn, _rnd);
    _changed();
    unawaited(_save());
  }

  /// 點一下換一種重複：不重複 → 整份清單重複 → 一直重複這首 → 不重複。
  Future<void> cycleRepeat() async {
    switch (player.loopMode) {
      case LoopMode.off:
        await player.setLoopMode(LoopMode.all);
        break;
      case LoopMode.all:
        await player.setLoopMode(LoopMode.one);
        break;
      case LoopMode.one:
        await player.setLoopMode(LoopMode.off);
        break;
    }
    unawaited(_save());
    notifyListeners();
  }

  // =====================================================================
  // 只聽這一段（A～B）
  // =====================================================================

  /// 現在這一格是不是已經是片段（片段不能再切一次）。
  bool get currentIsClip {
    final QEntry? e = currentEntry;
    return e != null && e.isClip;
  }

  /// 開始只聽 startMs～endMs（歌曲本身的時間）。loop 為 true 就一直重複。
  void startSegment(int startMs, int endMs, bool loop) {
    final QEntry? e = currentEntry;
    if (e == null || e.isClip) return;
    _userCmds++;
    int end = endMs;
    // 結束點就是歌曲最後面的話，提早 0.25 秒：不然播放器可能先跳到下一首，來不及重複。
    final int total = player.duration?.inMilliseconds ?? 0;
    if (total > 0 && end > total - 250) end = total - 250;
    if (startMs < 0 || end <= startMs) return;
    _segSub?.cancel();
    segment = AbSegment(
      uid: e.uid,
      startMs: startMs,
      endMs: end,
      loop: loop,
    );
    _segSeekAt = DateTime.now().millisecondsSinceEpoch;
    _segSub = player
        .createPositionStream(
          minPeriod: const Duration(milliseconds: 30),
          maxPeriod: const Duration(milliseconds: 80),
        )
        .listen(_onSegmentTick);
    unawaited(player.seek(Duration(milliseconds: startMs)));
    unawaited(player.play());
    notifyListeners();
  }

  void stopSegment() {
    if (segment == null) return;
    _dropSegment();
    notifyListeners();
  }

  void _dropSegment() {
    _segSub?.cancel();
    _segSub = null;
    segment = null;
  }

  void _onSegmentTick(Duration pos) {
    final AbSegment? seg = segment;
    if (seg == null) return;
    if (seg.uid != _q.curUid) {
      _dropSegment();
      notifyListeners();
      return;
    }
    if (pos.inMilliseconds < seg.endMs) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _segSeekAt < 350) return;
    _segSeekAt = now;
    if (seg.loop) {
      unawaited(player.seek(Duration(milliseconds: seg.startMs)));
    } else {
      _dropSegment();
      notifyListeners();
      if (player.hasNext) {
        _userCmds++;
        unawaited(player.seekToNext());
      } else {
        unawaited(player.pause());
      }
    }
  }
}
