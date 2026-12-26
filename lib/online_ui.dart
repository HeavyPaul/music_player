// 網路電台和 Podcast 的畫面：兩個分頁（電台、Podcast），搜尋、我的電台、追蹤的節目、單集清單。
// 播放走手機裡一般的播放器（佇列、迷你播放器、通知都一樣），這裡只負責找和點。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'controller.dart';
import 'i18n.dart';
import 'online.dart';
import 'player_page.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';
import 'bg_job.dart' show noteFail;

/// 首頁上面「Radio」「Podcasts」兩個標籤點開後直接顯示的內容（不用再進另一頁）。
Widget onlineRadioTab() => const _RadioTab();

Widget onlinePodcastTab() => const _PodcastTab();

// =====================================================================
// 小元件
// =====================================================================

class _OnlineHeader extends StatelessWidget {
  const _OnlineHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 4),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textMid,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.textLow, fontSize: 11.5, height: 1.45),
      ),
    );
  }
}

/// 電台圖示或節目封面（網路上拿不到就用一個圖示）。
class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, required this.icon, this.size = 48});

  final String url;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget fallback = IconCover(
      size: size,
      icon: icon,
      colors: const <Color>[AppColors.violet, AppColors.pink],
    );
    if (url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext c, Object e, StackTrace? s) => fallback,
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.hint,
    required this.onSubmit,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSubmit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmit,
        style: const TextStyle(color: AppColors.textHi, fontSize: 15.5),
        cursorColor: AppColors.pink,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AppColors.textLow, fontSize: 14.5),
          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMid),
          suffixIcon: IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
            onPressed: onClear,
          ),
          filled: true,
          fillColor: AppColors.glass,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// 主頁面：電台 / Podcast
// =====================================================================

// =====================================================================
// 電台
// =====================================================================

class _RadioTab extends StatefulWidget {
  const _RadioTab();

  @override
  State<_RadioTab> createState() => _RadioTabState();
}

class _RadioTabState extends State<_RadioTab> with AutomaticKeepAliveClientMixin<_RadioTab> {
  final TextEditingController _ctl = TextEditingController();
  List<RadioStation>? _popular;
  List<RadioStation>? _found;
  bool _busy = true; // 一打開就開始讀「最多人聽的電台」
  bool _offline = false;
  int _catTopic = -1; // 選到的主題（_kTopics 的位置），-1 = 沒選
  int _catLang = -1; // 選到的語言（_kLangs 的位置），-1 = 沒選

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPopular());
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _loadPopular() async {
    final String cc = WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '';
    List<RadioStation>? list;
    if (cc.length == 2) list = await OnlineApi.popularStations(countryCode: cc);
    if (list == null || list.length < 10) {
      final List<RadioStation>? world = await OnlineApi.popularStations();
      if (world != null) list = world;
    }
    if (!mounted) return;
    setState(() {
      _popular = list;
      _busy = false;
      _offline = list == null;
    });
  }

  Future<void> _search(String raw) async {
    final String q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _found = null;
        _offline = _popular == null;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _catTopic = -1;
      _catLang = -1;
      _busy = true;
      _offline = false;
    });
    final List<RadioStation>? r = await OnlineApi.searchStations(q);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _offline = r == null;
      _found = r ?? <RadioStation>[];
    });
  }

  void _clear() {
    _ctl.clear();
    setState(() {
      _catTopic = -1;
      _catLang = -1;
      _found = null;
      _offline = _popular == null;
    });
  }

  /// 點分類按鈕：主題和語言各選一個（再點一次取消），兩個一起選就是「這個語言的這類電台」。
  void _pickCat({int? topic, int? lang}) {
    setState(() {
      if (topic != null) _catTopic = _catTopic == topic ? -1 : topic;
      if (lang != null) _catLang = _catLang == lang ? -1 : lang;
    });
    _ctl.clear();
    unawaited(_loadCat());
  }

  Future<void> _loadCat() async {
    final int tp = _catTopic;
    final int lg = _catLang;
    if (tp < 0 && lg < 0) {
      setState(() {
        _found = null;
        _busy = false;
        _offline = _popular == null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _offline = false;
    });
    final List<RadioStation>? r = await OnlineApi.browseStations(
      tags: tp < 0 ? const <String>[] : _kTopics[tp].tags,
      language: lg < 0 ? '' : _kLangs[lg].key,
    );
    if (!mounted || tp != _catTopic || lg != _catLang) return; // 這段時間又選了別的，丟掉舊結果
    setState(() {
      _busy = false;
      _offline = r == null;
      _found = r ?? <RadioStation>[];
    });
  }

  Widget _chips(BuildContext context) {
    Widget chip(String label, bool on, VoidCallback tap) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: tap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: on ? AppColors.pink.withOpacity(0.28) : AppColors.glass,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: on ? AppColors.pink : AppColors.line),
            ),
            child: Text(
              label,
              style: TextStyle(color: on ? AppColors.textHi : AppColors.textMid, fontSize: 13.5),
            ),
          ),
        ),
      );
    }

    return Column(
      children: <Widget>[
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
            children: <Widget>[
              for (int i = 0; i < _kTopics.length; i++)
                chip(context.tr(_kTopics[i].labelKey), _catTopic == i, () => _pickCat(topic: i)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
            children: <Widget>[
              for (int i = 0; i < _kLangs.length; i++)
                chip(_kLangs[i].name, _catLang == i, () => _pickCat(lang: i)),
            ],
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  void _retry() {
    setState(() {
      _busy = true;
      _offline = false;
    });
    if (_catTopic >= 0 || _catLang >= 0) {
      unawaited(_loadCat());
    } else if (_found != null) {
      unawaited(_search(_ctl.text));
    } else {
      unawaited(_loadPopular());
    }
  }

  Future<void> _play(RadioStation s) async {
    showToast(context, context.tr('online_connecting'));
    final bool ok = await app.playQueue(<SongModel>[songOfStation(s)], 0);
    if (!mounted) return;
    if (ok) {
      unawaited(OnlineApi.countClick(s.id));
    } else {
      noteFail(context.tr('online_play_failed'));
    }
  }

  Widget _body(BuildContext context) {
    final List<RadioStation>? shown = _found ?? _popular;
    if (_busy && shown == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.pink));
    }
    if (_offline && (shown == null || shown.isEmpty)) {
      return EmptyState(
        icon: Icons.wifi_off_rounded,
        title: context.tr('online_offline'),
        primaryLabel: context.tr('online_retry'),
        onPrimary: _retry,
      );
    }
    final bool searching = _found != null;
    final List<Widget> rows = <Widget>[];
    if (!searching && online.stations.isNotEmpty) {
      rows.add(_SectionLabel(context.tr('online_my_stations')));
      for (final RadioStation s in online.stations) {
        rows.add(_StationTile(station: s, onPlay: _play));
      }
    }
    rows.add(_SectionLabel(context.tr(searching ? 'online_results' : 'online_popular')));
    if (shown == null || shown.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.all(22),
          child: Text(
            context.tr('online_no_results'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textLow, fontSize: 14.5),
          ),
        ),
      );
    } else {
      for (final RadioStation s in shown) {
        rows.add(_StationTile(station: s, onPlay: _play));
      }
    }
    rows.add(_Credit(context.tr('online_credit')));
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      children: rows,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: <Widget>[
        _SearchBox(
          controller: _ctl,
          hint: context.tr('online_search_radio'),
          onSubmit: _search,
          onClear: _clear,
        ),
        _chips(context),
        Expanded(
          child: ListenableBuilder(
            listenable: online,
            builder: (BuildContext c, Widget? w) => _body(c),
          ),
        ),
      ],
    );
  }
}

/// 電台分類：主題（名字翻譯成各國語言）。每一類用幾個 radio-browser 的標籤各查一次再合併。
class _Topic {
  const _Topic(this.labelKey, this.tags);
  final String labelKey;
  final List<String> tags;
}

const List<_Topic> _kTopics = <_Topic>[
  _Topic('cat_news', <String>['news']),
  _Topic('cat_sports', <String>['sports', 'sport']),
  _Topic('cat_talk', <String>['talk']),
  _Topic('cat_sleep', <String>['sleep', 'relaxation', 'meditation']),
  _Topic('cat_nature', <String>['nature', 'rain', 'white noise']),
  _Topic('cat_christmas', <String>['christmas', 'xmas']),
  _Topic('cat_lofi', <String>['lofi', 'chillhop']),
  _Topic('cat_classical', <String>['classical', 'piano']),
  _Topic('cat_jazz', <String>['jazz']),
  _Topic('cat_pop', <String>['pop']),
  _Topic('cat_rock', <String>['rock']),
  _Topic('cat_hiphop', <String>['hip hop', 'rap']),
  _Topic('cat_country', <String>['country']),
  _Topic('cat_dance', <String>['dance', 'electronic']),
];

/// 語言按鈕：用那個語言自己的寫法（學語言的人看得懂），key 是 radio-browser 用的英文小寫名字。
class _Lang {
  const _Lang(this.key, this.name);
  final String key;
  final String name;
}

const List<_Lang> _kLangs = <_Lang>[
  _Lang('english', 'English'),
  _Lang('spanish', 'Español'),
  _Lang('japanese', '日本語'),
  _Lang('korean', '한국어'),
  _Lang('chinese', '中文'),
  _Lang('french', 'Français'),
  _Lang('german', 'Deutsch'),
  _Lang('portuguese', 'Português'),
  _Lang('russian', 'Русский'),
  _Lang('indonesian', 'Indonesia'),
  _Lang('thai', 'ไทย'),
  _Lang('italian', 'Italiano'),
  _Lang('arabic', 'العربية'),
  _Lang('hindi', 'हिन्दी'),
];

class _StationTile extends StatelessWidget {
  const _StationTile({required this.station, required this.onPlay});

  final RadioStation station;
  final void Function(RadioStation) onPlay;

  @override
  Widget build(BuildContext context) {
    final bool saved = online.hasStation(station.id);
    final int songId = onlineSongId('radio:${station.id}');
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext c, Widget? w) {
        final bool playing = app.current?.id == songId;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onPlay(station),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 0, 7),
              child: Row(
                children: <Widget>[
                  _Thumb(url: station.favicon, icon: Icons.radio_rounded),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          station.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: playing ? AppColors.pink : AppColors.textHi,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (station.subtitle.isNotEmpty)
                          Text(
                            station.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textMid, fontSize: 12.5),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: c.tr(saved ? 'online_unsave' : 'online_save'),
                    icon: Icon(
                      saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: saved ? AppColors.pink : AppColors.textMid,
                    ),
                    onPressed: () => unawaited(online.toggleStation(station)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// =====================================================================
// Podcast
// =====================================================================

class _PodcastTab extends StatefulWidget {
  const _PodcastTab();

  @override
  State<_PodcastTab> createState() => _PodcastTabState();
}

class _PodcastTabState extends State<_PodcastTab> with AutomaticKeepAliveClientMixin<_PodcastTab> {
  final TextEditingController _ctl = TextEditingController();
  List<PodcastShow>? _found;
  bool _busy = false;
  bool _offline = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _openShow(PodcastShow s) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (BuildContext c) => PodcastPage(show: s)),
    );
  }

  Future<void> _search(String raw) async {
    final String q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _found = null;
        _offline = false;
      });
      return;
    }
    final String lower = q.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      // 貼的是 RSS 連結：直接打開那個節目。
      _openShow(PodcastShow(feedUrl: q, title: q));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _offline = false;
    });
    final String cc = WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '';
    final List<PodcastShow>? r = await OnlineApi.searchPodcasts(q, countryCode: cc);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _offline = r == null;
      _found = r ?? <PodcastShow>[];
    });
  }

  void _clear() {
    _ctl.clear();
    setState(() {
      _found = null;
      _offline = false;
    });
  }

  Widget _body(BuildContext context) {
    if (_busy) {
      return const Center(child: CircularProgressIndicator(color: AppColors.pink));
    }
    if (_offline) {
      return EmptyState(
        icon: Icons.wifi_off_rounded,
        title: context.tr('online_offline'),
        primaryLabel: context.tr('online_retry'),
        onPrimary: () => unawaited(_search(_ctl.text)),
      );
    }
    final List<PodcastShow>? found = _found;
    final List<Widget> rows = <Widget>[];
    if (found != null) {
      rows.add(_SectionLabel(context.tr('online_results')));
      if (found.isEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.all(22),
            child: Text(
              context.tr('online_no_results'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textLow, fontSize: 14.5),
            ),
          ),
        );
      }
      for (final PodcastShow s in found) {
        rows.add(_ShowTile(show: s, onOpen: _openShow));
      }
    } else if (online.shows.isNotEmpty) {
      rows.add(_SectionLabel(context.tr('online_my_shows')));
      for (final PodcastShow s in online.shows) {
        rows.add(_ShowTile(show: s, onOpen: _openShow));
      }
    } else {
      return EmptyState(
        icon: Icons.headphones_rounded,
        title: context.tr('online_tab_pod'),
        message: context.tr('online_empty_pod'),
      );
    }
    rows.add(_Credit(context.tr('online_credit')));
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      children: rows,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: <Widget>[
        _SearchBox(
          controller: _ctl,
          hint: context.tr('online_search_pod'),
          onSubmit: _search,
          onClear: _clear,
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: online,
            builder: (BuildContext c, Widget? w) => _body(c),
          ),
        ),
      ],
    );
  }
}

class _ShowTile extends StatelessWidget {
  const _ShowTile({required this.show, required this.onOpen});

  final PodcastShow show;
  final void Function(PodcastShow) onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onOpen(show),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
          child: Row(
            children: <Widget>[
              _Thumb(url: show.art, icon: Icons.headphones_rounded, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      show.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (show.author.isNotEmpty)
                      Text(
                        show.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textMid, fontSize: 12.5),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textLow),
            ],
          ),
        ),
      ),
    );
  }
}

/// 一個 Podcast 節目：封面、追蹤按鈕、單集清單。點一集就直接串流播放（不下載）。
class PodcastPage extends StatefulWidget {
  const PodcastPage({super.key, required this.show});

  final PodcastShow show;

  @override
  State<PodcastPage> createState() => _PodcastPageState();
}

class _PodcastPageState extends State<PodcastPage> {
  PodcastFeed? _feed;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!_busy || _failed) {
      // 重試時才需要重畫；第一次打開時畫面本來就是「讀取中」。
      setState(() {
        _busy = true;
        _failed = false;
      });
    }
    final PodcastFeed? f = await OnlineApi.loadFeed(widget.show.feedUrl);
    if (!mounted) return;
    setState(() {
      _feed = f;
      _busy = false;
      _failed = f == null;
    });
  }

  /// 節目的資料：讀到 RSS 以後用 RSS 裡的名字、作者、封面。
  PodcastShow get _show {
    final PodcastFeed? f = _feed;
    if (f == null) return widget.show;
    return PodcastShow(
      feedUrl: widget.show.feedUrl,
      title: f.title.isNotEmpty ? f.title : widget.show.title,
      author: f.author.isNotEmpty ? f.author : widget.show.author,
      art: f.art.isNotEmpty ? f.art : widget.show.art,
    );
  }

  Future<void> _play(PodcastEpisode e) async {
    showToast(context, context.tr('online_connecting'));
    final bool ok = await app.playQueue(<SongModel>[songOfEpisode(_show, e)], 0);
    if (!mounted) return;
    if (!ok) noteFail(context.tr('online_play_failed'));
  }

  Widget _episode(BuildContext context, PodcastEpisode e) {
    final bool playing = app.current?.id == onlineSongId('pod:${e.url}');
    final List<String> meta = <String>[];
    if (e.date.isNotEmpty) meta.add(e.date);
    if (e.durationSec > 0) meta.add(fmtMs(e.durationSec * 1000));
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => unawaited(_play(e)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          child: Row(
            children: <Widget>[
              Icon(
                playing ? Icons.volume_up_rounded : Icons.play_circle_outline_rounded,
                color: playing ? AppColors.pink : AppColors.textMid,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      e.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: playing ? AppColors.pink : AppColors.textHi,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    if (meta.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          meta.join(' · '),
                          style: const TextStyle(color: AppColors.textMid, fontSize: 12.5),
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

  Widget _body(BuildContext context) {
    final PodcastFeed? f = _feed;
    if (_busy) {
      return const Center(child: CircularProgressIndicator(color: AppColors.pink));
    }
    if (_failed || f == null) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: context.tr('online_feed_failed'),
        primaryLabel: context.tr('online_retry'),
        onPrimary: () => unawaited(_load()),
      );
    }
    final PodcastShow show = _show;
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext c, Widget? w) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Row(
                children: <Widget>[
                  _Thumb(url: show.art, icon: Icons.headphones_rounded, size: 84),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          show.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textHi,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (show.author.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              show.author,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.textMid, fontSize: 13),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _SectionLabel(c.tr('online_episodes')),
            if (f.episodes.isEmpty)
              Padding(
                padding: const EdgeInsets.all(22),
                child: Text(
                  c.tr('online_no_results'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textLow, fontSize: 14.5),
                ),
              ),
            for (final PodcastEpisode e in f.episodes) _episode(c, e),
            _Credit(c.tr('online_credit')),
          ],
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
          bottom: false,
          child: Column(
            children: <Widget>[
              ListenableBuilder(
                listenable: online,
                builder: (BuildContext c, Widget? w) {
                  final bool followed = online.hasShow(widget.show.feedUrl);
                  return _OnlineHeader(
                    title: _show.title,
                    trailing: IconButton(
                      tooltip: c.tr(followed ? 'online_unfollow' : 'online_follow'),
                      icon: Icon(
                        followed ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                        color: followed ? AppColors.pink : AppColors.textHi,
                      ),
                      onPressed: () => unawaited(online.toggleShow(_show)),
                    ),
                  );
                },
              ),
              Expanded(child: _body(context)),
              const MiniPlayer(),
            ],
          ),
        ),
      ),
    );
  }
}
