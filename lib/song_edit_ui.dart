// 編輯歌曲資訊：歌名、歌手、封面。只改 App 裡顯示的，不會動到手機裡的歌曲檔案。
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'entitlements.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artist_guess.dart';
import 'guess_ui.dart';
import 'artwork.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'bg_job.dart' show noteFail;

/// 改歌名／歌手／封面的視窗。按了「儲存」回傳 true，取消或點外面關掉回傳 false。
Future<bool> showEditSong(BuildContext context, SongModel song) async {
  final bool? saved = await showAppSheet<bool>(context, (BuildContext c) => _EditSongSheet(song: song));
  return saved ?? false;
}

class _EditSongSheet extends StatefulWidget {
  const _EditSongSheet({required this.song});

  final SongModel song;

  @override
  State<_EditSongSheet> createState() => _EditSongSheetState();
}

class _EditSongSheetState extends State<_EditSongSheet> {
  late final TextEditingController _title = TextEditingController(text: widget.song.title);
  late final TextEditingController _artist = TextEditingController(
    text: (widget.song.artist == null || widget.song.artist == '<unknown>') ? '' : widget.song.artist,
  );

  /// null = 沒動；'' = 拿掉自己選的封面；否則是新圖檔路徑。
  String? _cover;
  bool _busy = false;
  bool _guessing = false;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_busy) return;
    if (!requireVip(context, Feature.cover)) return;
    _busy = true;
    try {
      final String path = await nativeTools.pickImage();
      if (path.isNotEmpty && mounted) setState(() => _cover = path);
    } finally {
      _busy = false;
    }
  }

  Future<void> _guess() async {
    if (_guessing) return;
    if (!requireVip(context, Feature.guess)) return;
    setState(() => _guessing = true);
    List<String> names = <String>[];
    bool net = false;
    try {
      names = await ArtistGuesser.candidates(_title.text, widget.song.duration);
    } on GuessNetworkError {
      net = true;
    }
    if (!mounted) return;
    setState(() => _guessing = false);
    if (net) {
      noteFail(context.tr('guess_offline'), why: context.tr('guess_offline_why'));
    } else if (names.isEmpty) {
      noteFail(
        context.tr('guess_none_t', <String, String>{'t': _title.text}),
        why: context.tr('guess_none_why'),
      );
    } else {
      final String? pick = await chooseGuessedArtist(context, names);
      if (pick != null && mounted) setState(() => _artist.text = pick);
    }
  }

  Future<void> _save() async {
    final NavigatorState nav = Navigator.of(context);
    await app.editSong(
      widget.song,
      title: _title.text,
      artist: _artist.text,
      cover: _cover,
    );
    nav.pop(true);
  }

  Widget _preview() {
    final String? own = _cover ?? app.coverPathOf(widget.song.id);
    if (own != null && own.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.file(
          File(own),
          width: 96,
          height: 96,
          fit: BoxFit.cover,
          errorBuilder: (BuildContext c, Object e, StackTrace? s) =>
              CoverArt(id: widget.song.id, size: 96, radius: 16),
        ),
      );
    }
    return CoverArt(id: widget.song.id, size: 96, radius: 16);
  }

  @override
  Widget build(BuildContext context) {
    final bool hasOwn = (_cover == null && app.coverPathOf(widget.song.id) != null) ||
        (_cover != null && _cover!.isNotEmpty);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                context.tr('edit_info_title'),
                style: const TextStyle(color: AppColors.textHi, fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  _preview(),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        OutlinedButton.icon(
                          onPressed: () => unawaited(_pick()),
                          icon: const Icon(Icons.image_rounded),
                          label: Text(context.tr('edit_cover_pick')),
                        ),
                        if (hasOwn)
                          TextButton(
                            onPressed: () => setState(() => _cover = ''),
                            child: Text(context.tr('edit_cover_remove')),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                maxLength: 80,
                style: const TextStyle(color: AppColors.textHi),
                decoration: InputDecoration(labelText: context.tr('edit_title')),
              ),
              TextField(
                controller: _artist,
                maxLength: 80,
                style: const TextStyle(color: AppColors.textHi),
                decoration: InputDecoration(labelText: context.tr('edit_artist')),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    final SplitParts? r = splitArtistTitle(_title.text);
                    if (r == null) {
                      noteFail(
                        context.tr('split_fail_t', <String, String>{'t': _title.text}),
                        why: context.tr('split_none_t', <String, String>{'t': _title.text}),
                      );
                      return;
                    }
                    setState(() {
                      _artist.text = r.artist;
                      _title.text = r.title;
                    });
                  },
                  icon: const Icon(Icons.call_split_rounded),
                  label: Text(context.tr('split_one')),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _guessing ? null : () => unawaited(_guess()),
                  icon: _guessing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.travel_explore_rounded),
                  label: Text(context.tr('guess_one')),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.tr('edit_note'),
                style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.tr('cancel')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => unawaited(_save()),
                    child: Text(context.tr('save')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
