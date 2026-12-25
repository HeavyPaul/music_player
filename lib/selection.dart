// 這個檔案管「一次選很多首歌」：目前選了哪些，以及選取時上面、下面出現的列。

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'merge_ui.dart';
import 'queue_page.dart';
import 'sheets.dart';
import 'theme.dart';

/// 多選模式的狀態。每個頁面各自一份。
class SongSelection extends ChangeNotifier {
  bool mode = false;
  final Set<int> ids = <int>{};

  int get count => ids.length;

  bool isSelected(int id) => ids.contains(id);

  /// 長按某一首，開始多選。
  void begin(int firstId) {
    mode = true;
    ids.clear();
    ids.add(firstId);
    notifyListeners();
  }

  /// 按上方的「勾選」圖示，進入多選但先不選任何一首。
  void enter() {
    if (mode) return;
    mode = true;
    ids.clear();
    notifyListeners();
  }

  void toggle(int id) {
    if (!ids.remove(id)) {
      ids.add(id);
    }
    notifyListeners();
  }

  void selectAll(List<SongModel> list) {
    for (final SongModel s in list) {
      ids.add(s.id);
    }
    notifyListeners();
  }

  void deselectAll() {
    ids.clear();
    notifyListeners();
  }

  void exit() {
    if (!mode && ids.isEmpty) return;
    mode = false;
    ids.clear();
    notifyListeners();
  }

  /// 照畫面上的順序，挑出被選到的歌。
  List<SongModel> pick(List<SongModel> shown) {
    final List<SongModel> out = <SongModel>[];
    for (final SongModel s in shown) {
      if (ids.contains(s.id)) out.add(s);
    }
    return out;
  }
}

/// 多選模式時，放在最上面的那一列：關閉、已選幾首、全選。
class SelectionHeader extends StatelessWidget {
  const SelectionHeader({
    super.key,
    required this.selection,
    required this.shown,
  });

  final SongSelection selection;

  /// 畫面上目前顯示的歌（「全選」用）。
  final List<SongModel> shown;

  @override
  Widget build(BuildContext context) {
    final bool all = shown.isNotEmpty && selection.count >= shown.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textHi),
            onPressed: selection.exit,
          ),
          Expanded(
            child: Text(
              context.trn('n_selected', selection.count),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              if (all) {
                selection.deselectAll();
              } else {
                selection.selectAll(shown);
              }
            },
            child: Text(
              all ? context.tr('select_none') : context.tr('select_all'),
              style: const TextStyle(
                color: AppColors.pink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 多選模式時，放在最下面的動作列。
class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar({
    super.key,
    required this.selection,
    required this.shown,
    this.playlist,
  });

  final SongSelection selection;

  /// 畫面上目前顯示的歌。每次按下才會呼叫，所以一定是最新的。
  final List<SongModel> Function() shown;

  /// 如果是在某個自訂播放清單裡，就多一個「從清單移除」。
  final UserPlaylist? playlist;

  List<SongModel> _picked() => selection.pick(shown());

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.of(context).padding.bottom;
    return ListenableBuilder(
      listenable: selection,
      builder: (BuildContext context, Widget? child) {
        final bool on = selection.count > 0;
        // 選到的歌全部都已經是最愛：愛心變實心，再按一次就是全部取消最愛。
        final bool allFav = on && _picked().every((SongModel s) => app.isFav(s.id));
        return Container(
          padding: EdgeInsets.fromLTRB(6, 8, 6, 8 + bottom),
          decoration: const BoxDecoration(
            color: Color(0xF21B1F3B),
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: Row(
            children: <Widget>[
              _BarButton(
                icon: Icons.playlist_play_rounded,
                label: context.tr('sel_play_next'),
                enabled: on,
                locked: app.hasQueue &&
                    vip.queueSlotsLeft(app.queuedUp.length) <= 0,
                onTap: () async {
                  final List<SongModel> list = _picked();
                  await queueNextFlow(context, list);
                  selection.exit();
                },
              ),
              _BarButton(
                icon: Icons.queue_music_rounded,
                label: context.tr('sel_queue_list'),
                enabled: true,
                onTap: () => openQueue(context),
              ),
              _BarButton(
                icon: Icons.playlist_add_rounded,
                label: context.tr('sel_playlist'),
                enabled: on,
                onTap: () {
                  final List<SongModel> list = _picked();
                  showAddToPlaylist(context, list, onDone: selection.exit);
                },
              ),
              _BarButton(
                icon: allFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: allFav ? AppColors.pink : null,
                label: context.tr('sel_favourite'),
                enabled: on,
                onTap: () {
                  final List<SongModel> list = _picked();
                  if (list.isNotEmpty && list.every((SongModel s) => app.isFav(s.id))) {
                    final int gone = app.removeFavourites(list);
                    selection.exit();
                    if (gone > 0) {
                      showToast(context, context.trn('toast_fav_removed', gone));
                    }
                    return;
                  }
                  final int n = app.addFavourites(list);
                  selection.exit();
                  if (n > 0) {
                    showToast(context, context.trn('toast_fav_added', n));
                  }
                },
              ),
              if (playlist != null)
                _BarButton(
                  icon: Icons.playlist_remove_rounded,
                  label: context.tr('sel_remove'),
                  enabled: on,
                  onTap: () {
                    final List<SongModel> list = _picked();
                    app.removeSongsFromPlaylist(playlist!, list);
                    selection.exit();
                  },
                ),
              if (kNativeEnabled)
                _BarButton(
                  icon: Icons.merge_type_rounded,
                  label: context.tr('sel_merge'),
                  enabled: selection.count >= 2,
                  onTap: () async {
                    final List<SongModel> list = _picked();
                    final bool done = await mergeSongsFlow(context, list);
                    if (done) selection.exit();
                  },
                ),
              if (kNativeEnabled)
                _BarButton(
                  icon: Icons.delete_outline_rounded,
                  label: context.tr('delete'),
                  enabled: on,
                  onTap: () async {
                    final List<SongModel> list = _picked();
                    final bool done = await deleteSongsFlow(context, list);
                    if (done) selection.exit();
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.locked = false,
    this.color,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  /// 圖示的顏色（沒給就用預設的）。
  final Color? color;

  /// 這個功能被鎖住（要 VIP）：變灰色，但還是可以點，點了才會提醒。
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Opacity(
        opacity: enabled ? 1.0 : 0.35,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  icon,
                  color: locked ? AppColors.textLow : (color ?? AppColors.textHi),
                  size: 24,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: locked ? AppColors.textLow : AppColors.textMid,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
