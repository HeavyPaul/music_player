// 播放佇列的「純邏輯」：誰排在第幾個、插播下一首、隨機排列、移除、搬移。
// 這個檔案完全不依賴 Flutter 或外掛，所以可以單獨用程式測試。
// 真正的播放器（just_audio）在 controller.dart 裡，會照這裡的結果同步。

import 'dart:math';

/// 這首歌是怎麼進到佇列裡的。
const int kKindContext = 0; // 來自清單（專輯、播放清單、搜尋結果…）
const int kKindNext = 1; // 使用者按了「播放下一首」
const int kKindAdded = 2; // 使用者按了「加到佇列」（排在最後面）

/// 佇列裡的一格。建立之後不會再改。
class QEntry {
  const QEntry({
    required this.uid,
    required this.songId,
    this.kind = kKindContext,
    this.rank = 0,
    this.clipStartMs = -1,
    this.clipEndMs = -1,
    this.label = '',
  });

  /// 這一格自己的編號（同一首歌排兩次，編號也不一樣）。
  final int uid;
  final int songId;
  final int kind;

  /// 它在原本那份清單裡的順序，關掉隨機播放時用來排回去。
  final int rank;

  /// 只播一段（片段）時的開始、結束毫秒；一般歌曲是 -1。
  final int clipStartMs;
  final int clipEndMs;
  final String label;

  bool get isClip => clipStartMs >= 0 && clipEndMs > clipStartMs;

  bool get isUser => kind != kKindContext;
}

class QueueModel {
  final List<QEntry> entries = <QEntry>[];

  /// 現在正在播的那一格的 uid；還沒播任何東西時是 -1。
  int curUid = -1;
  int _nextUid = 1;

  int get length => entries.length;

  int indexOfUid(int uid) {
    for (int i = 0; i < entries.length; i++) {
      if (entries[i].uid == uid) return i;
    }
    return -1;
  }

  int get curIndex => indexOfUid(curUid);

  QEntry make(
    int songId, {
    int kind = kKindContext,
    int rank = 0,
    int clipStartMs = -1,
    int clipEndMs = -1,
    String label = '',
  }) {
    final QEntry e = QEntry(
      uid: _nextUid,
      songId: songId,
      kind: kind,
      rank: rank,
      clipStartMs: clipStartMs,
      clipEndMs: clipEndMs,
      label: label,
    );
    _nextUid += 1;
    return e;
  }

  /// 換成一份全新的歌曲清單，回傳要從第幾格開始播。
  /// shuffle 為 true 時：被點的那首放第一個，其餘隨機排。
  int resetSongs(List<int> songIds, int start, bool shuffle, Random rnd) {
    final List<QEntry> all = <QEntry>[];
    for (int i = 0; i < songIds.length; i++) {
      all.add(make(songIds[i], rank: i));
    }
    entries.clear();
    if (!shuffle) {
      entries.addAll(all);
      curUid = all[start].uid;
      return start;
    }
    final QEntry first = all[start];
    final List<QEntry> rest = <QEntry>[];
    for (int i = 0; i < all.length; i++) {
      if (i != start) rest.add(all[i]);
    }
    rest.shuffle(rnd);
    entries.add(first);
    entries.addAll(rest);
    curUid = first.uid;
    return 0;
  }

  /// 換成一份現成的清單（例如一串片段）。
  int resetWith(List<QEntry> list, int start) {
    entries.clear();
    entries.addAll(list);
    curUid = list[start].uid;
    return start;
  }

  /// 「播放下一首」該插在哪一格：
  /// 在現在這首之後，並且排在先前已經按過「播放下一首」的那一串後面，
  /// 所以連按好幾次，會依序變成下一首、下下一首、下下下一首…
  int nextInsertIndex() {
    final int ci = curIndex;
    int pos = ci < 0 ? 0 : ci + 1;
    while (pos < entries.length && entries[pos].kind == kKindNext) {
      pos += 1;
    }
    return pos;
  }

  int insertNext(QEntry e) {
    final int pos = nextInsertIndex();
    entries.insert(pos, e);
    return pos;
  }

  /// 一次插入好幾首，維持給的順序。回傳第一首插入的位置。
  int insertNextMany(List<QEntry> list) {
    final int first = nextInsertIndex();
    int pos = first;
    for (final QEntry e in list) {
      entries.insert(pos, e);
      pos += 1;
    }
    return first;
  }

  /// 加到最後面，回傳第一首的位置。
  int addToEnd(List<QEntry> list) {
    final int first = entries.length;
    entries.addAll(list);
    return first;
  }

  /// 移除第 index 格。正在播的那一格不能移除，會回傳 false。
  bool removeAt(int index) {
    if (index < 0 || index >= entries.length) return false;
    if (entries[index].uid == curUid) return false;
    entries.removeAt(index);
    return true;
  }

  /// 把第 from 格搬到第 to 格（跟 List 先移除再插入的意思一樣）。
  bool move(int from, int to) {
    if (from < 0 || from >= entries.length) return false;
    if (to < 0 || to >= entries.length) return false;
    if (from == to) return false;
    final QEntry e = entries.removeAt(from);
    entries.insert(to, e);
    return true;
  }

  /// 清掉現在這首之後所有還沒播的，回傳清掉幾首。
  int clearUpcoming() {
    final int ci = curIndex;
    final int from = ci < 0 ? 0 : ci + 1;
    final int n = entries.length - from;
    if (n <= 0) return 0;
    entries.removeRange(from, entries.length);
    return n;
  }

  /// 還沒播的部分（不含現在這首）。
  List<QEntry> upcoming() {
    final int ci = curIndex;
    final int from = ci < 0 ? 0 : ci + 1;
    if (from >= entries.length) return <QEntry>[];
    return entries.sublist(from);
  }

  /// 還沒播的部分裡，使用者自己排進來的歌（按「播放下一首」加入的），照順序。
  /// 這就是畫面上的「待播清單」。
  List<QEntry> upcomingUser() {
    final List<QEntry> out = <QEntry>[];
    for (final QEntry e in upcoming()) {
      if (e.isUser) out.add(e);
    }
    return out;
  }

  /// 還沒播的部分裡，來自原本清單的歌，照順序。待播清單播完之後會接著播這些。
  List<QEntry> upcomingContext() {
    final List<QEntry> out = <QEntry>[];
    for (final QEntry e in upcoming()) {
      if (!e.isUser) out.add(e);
    }
    return out;
  }

  /// 待播清單（還沒播、使用者排進來的歌）的第 k 首（從 0 算起），
  /// 在整個佇列裡是第幾格。找不到回傳 -1。
  int userSlot(int k) {
    if (k < 0) return -1;
    final int ci = curIndex;
    final int from = ci < 0 ? 0 : ci + 1;
    int seen = 0;
    for (int i = from; i < entries.length; i++) {
      if (entries[i].isUser) {
        if (seen == k) return i;
        seen += 1;
      }
    }
    return -1;
  }

  /// 清空待播清單（還沒播、使用者排進來的歌），原本清單的歌不動。回傳清掉幾首。
  int clearUpcomingUser() {
    final int ci = curIndex;
    final int from = ci < 0 ? 0 : ci + 1;
    int n = 0;
    for (int i = entries.length - 1; i >= from; i--) {
      if (entries[i].isUser) {
        entries.removeAt(i);
        n += 1;
      }
    }
    return n;
  }

  /// 重排「還沒播、而且是來自清單」的歌：
  /// shuffle 為 true 就隨機，false 就照原本的順序排回去。
  /// 使用者自己插播／加入的歌，位置完全不動。
  void reorderUpcoming(bool shuffle, Random rnd) {
    final int ci = curIndex;
    final int from = ci < 0 ? 0 : ci + 1;
    final List<int> slots = <int>[];
    final List<QEntry> movable = <QEntry>[];
    for (int i = from; i < entries.length; i++) {
      if (entries[i].kind == kKindContext) {
        slots.add(i);
        movable.add(entries[i]);
      }
    }
    if (movable.length < 2) return;
    if (shuffle) {
      movable.shuffle(rnd);
    } else {
      movable.sort((QEntry a, QEntry b) => a.rank.compareTo(b.rank));
    }
    for (int k = 0; k < slots.length; k++) {
      entries[slots[k]] = movable[k];
    }
  }
}
