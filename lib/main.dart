import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupNote;
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.yourname.musicplayer.channel.audio',
      androidNotificationChannelName: 'Music playback',
      androidNotificationOngoing: true,
    );
  } catch (e) {
    // The app still works without the notification controls.
    startupNote = '背景播放無法啟動：$e';
  }
  runApp(MusicApp(startupNote: startupNote));
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key, this.startupNote});

  final String? startupNote;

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
      home: LibraryPage(startupNote: startupNote),
    );
  }
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.startupNote});

  final String? startupNote;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _query = OnAudioQuery();
  final _player = AudioPlayer();
  List<SongModel> _songs = [];
  bool _loading = true;
  bool _denied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Start scanning after the first frame so setState is always safe.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSongs());
  }

  Future<void> _loadSongs() async {
    setState(() {
      _loading = true;
      _denied = false;
      _error = null;
    });
    try {
      // Android 13+ uses READ_MEDIA_AUDIO; older versions use storage.
      var status = await Permission.audio.request();
      if (!status.isGranted) status = await Permission.storage.request();
      if (!status.isGranted) {
        if (!mounted) return;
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
      if (!mounted) return;
      setState(() {
        _songs = songs.where((s) => (s.isMusic ?? true) && s.uri != null).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _play(int index) async {
    try {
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
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('無法播放這首歌：$e')),
      );
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_songs.isEmpty ? '我的音樂' : '我的音樂（${_songs.length}）'),
        actions: [
          IconButton(
            tooltip: '重新掃描',
            icon: const Icon(Icons.refresh),
            onPressed: _loadSongs,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (widget.startupNote != null)
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.errorContainer,
                padding: const EdgeInsets.all(8),
                child: Text(widget.startupNote!),
              ),
            Expanded(child: _body()),
            if (_player.audioSource != null) NowPlayingBar(player: _player),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('讀取音樂時發生錯誤：'),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _loadSongs, child: const Text('重試')),
            ],
          ),
        ),
      );
    }
    if (_denied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('請允許讀取音樂，才能顯示手機裡的歌。'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: openAppSettings,
              child: const Text('開啟設定'),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _loadSongs, child: const Text('重新嘗試')),
          ],
        ),
      );
    }
    if (_songs.isEmpty) {
      return const Center(child: Text('手機裡找不到音樂檔。'));
    }
    return ListView.builder(
      itemCount: _songs.length,
      itemBuilder: (context, i) {
        final s = _songs[i];
        return ListTile(
          leading: SizedBox(
            width: 48,
            height: 48,
            child: QueryArtworkWidget(
              id: s.id,
              type: ArtworkType.AUDIO,
              nullArtworkWidget: const Icon(Icons.music_note, size: 36),
            ),
          ),
          title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            s.artist == '<unknown>' ? '未知歌手' : (s.artist ?? ''),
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
