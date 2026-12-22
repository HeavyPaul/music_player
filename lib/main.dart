import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

// Google's official TEST banner ad unit. Replace with your own AdMob ad unit
// ID before publishing (never click your own live ads).
const String kBannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.musicplayer.channel.audio',
    androidNotificationChannelName: 'Music playback',
    androidNotificationOngoing: true,
  );
  await MobileAds.instance.initialize();
  runApp(const MusicApp());
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Music Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const LibraryPage(),
    );
  }
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _query = OnAudioQuery();
  final _player = AudioPlayer();
  List<SongModel> _songs = [];
  bool _loading = true;
  bool _denied = false;
  BannerAd? _banner;

  @override
  void initState() {
    super.initState();
    _loadSongs();
    _loadBanner();
  }

  Future<void> _loadSongs() async {
    // Android 13+ uses READ_MEDIA_AUDIO; older versions use storage.
    var status = await Permission.audio.request();
    if (!status.isGranted) status = await Permission.storage.request();
    if (!status.isGranted) {
      setState(() {
        _loading = false;
        _denied = true;
      });
      return;
    }
    final songs = await _query.querySongs(
      sortType: SongSortType.TITLE,
      orderType: OrderType.ASC_OR_SMALLER,
      uriType: UriType.EXTERNAL,
    );
    setState(() {
      _songs = songs.where((s) => (s.isMusic ?? true)).toList();
      _loading = false;
    });
  }

  void _loadBanner() {
    if (!Platform.isAndroid) return;
    BannerAd(
      adUnitId: kBannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) => setState(() => _banner = ad as BannerAd),
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    ).load();
  }

  Future<void> _play(int index) async {
    final playlist = ConcatenatingAudioSource(
      children: [
        for (final s in _songs)
          AudioSource.uri(
            Uri.parse(s.uri!),
            tag: MediaItem(
              id: '${s.id}',
              title: s.title,
              artist: s.artist == '<unknown>' ? null : s.artist,
              album: s.album,
            ),
          ),
      ],
    );
    await _player.setAudioSource(playlist, initialIndex: index);
    _player.play();
    setState(() {});
  }

  @override
  void dispose() {
    _banner?.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Music')),
      body: Column(
        children: [
          Expanded(child: _body()),
          if (_player.audioSource != null) NowPlayingBar(player: _player),
          if (_banner != null)
            SizedBox(
              width: _banner!.size.width.toDouble(),
              height: _banner!.size.height.toDouble(),
              child: AdWidget(ad: _banner!),
            ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_denied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Allow access to your music to continue.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: openAppSettings,
              child: const Text('Open settings'),
            ),
          ],
        ),
      );
    }
    if (_songs.isEmpty) {
      return const Center(child: Text('No music found on this device.'));
    }
    return ListView.builder(
      itemCount: _songs.length,
      itemBuilder: (context, i) {
        final s = _songs[i];
        return ListTile(
          leading: QueryArtworkWidget(
            id: s.id,
            type: ArtworkType.AUDIO,
            nullArtworkWidget: const Icon(Icons.music_note, size: 36),
          ),
          title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            s.artist == '<unknown>' ? 'Unknown artist' : (s.artist ?? ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => _play(i),
        );
      },
    );
  }
}

class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, required this.player});
  final AudioPlayer player;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: StreamBuilder<SequenceState?>(
        stream: player.sequenceStateStream,
        builder: (context, snap) {
          final tag = snap.data?.currentSource?.tag;
          final title = tag is MediaItem ? tag.title : '';
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StreamBuilder<Duration>(
                stream: player.positionStream,
                builder: (context, pos) {
                  final total = player.duration?.inMilliseconds ?? 1;
                  final cur = (pos.data?.inMilliseconds ?? 0).clamp(0, total);
                  return Slider(
                    value: cur.toDouble(),
                    max: total.toDouble(),
                    onChanged: (v) =>
                        player.seek(Duration(milliseconds: v.toInt())),
                  );
                },
              ),
              Row(
                children: [
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_previous),
                    onPressed: player.seekToPrevious,
                  ),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    builder: (context, st) {
                      final playing = st.data?.playing ?? false;
                      return IconButton(
                        iconSize: 40,
                        icon: Icon(playing
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled),
                        onPressed: playing ? player.pause : player.play,
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next),
                    onPressed: player.seekToNext,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
