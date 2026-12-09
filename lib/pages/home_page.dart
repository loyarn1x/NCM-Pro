import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../../core/state/auth_controller.dart';
import '../ui/motion/app_page_route.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';
import 'cloud_page.dart';
import 'daily_page.dart';
import 'playlist_detail_page.dart';
import 'radio_page.dart';
import 'ranking_page.dart';

/// 首页：问候标题 + 快捷入口 + 每日推荐 / 推荐歌单 / 排行榜。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Song> _daily = [];
  List<Playlist> _playlists = [];
  List<Playlist> _toplists = [];
  bool _loading = true;
  String? _error;
  bool _wasLoggedIn = false;
  AuthController? _auth;

  @override
  void initState() {
    super.initState();
    // context.client 不是 InheritedWidget，可以在 initState 安全读取。
    _loadAll();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Inherited 服务必须在 initState 完成后才能建立依赖。
    if (_auth == null) {
      _auth = context.auth;
      _wasLoggedIn = _auth!.isLoggedIn;
      _auth!.addListener(_onAuthChanged);
    }
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final loggedIn = _auth?.isLoggedIn ?? false;
    if (loggedIn != _wasLoggedIn) {
      _wasLoggedIn = loggedIn;
      _loadAll();
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }

  Future<void> _loadAll({bool force = false}) async {
    final client = context.client;
    // 已有数据时刷新不回到全屏 loading，避免切回首页闪屏；首次才显示加载态。
    final firstLoad = _daily.isEmpty && _playlists.isEmpty && _toplists.isEmpty;
    if (firstLoad) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    // 三个区块互不依赖，并发拉取：总耗时 = max(各请求)，而非串行相加。
    final results = await Future.wait<dynamic>([
      _safe(client.dailyRecommend(force: force), const <Song>[]),
      _safe(client.personalized(limit: 20, force: force), const <Playlist>[]),
      _safe(client.toplist(force: force), const <Playlist>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _daily = results[0] as List<Song>;
      _playlists = results[1] as List<Playlist>;
      _toplists = results[2] as List<Playlist>;
      _loading = false;
      _error = (_playlists.isEmpty && _toplists.isEmpty) ? '部分内容加载失败' : null;
    });
  }

  Future<T> _safe<T>(Future<T> future, T fallback) async {
    try {
      return await future;
    } catch (_) {
      return fallback;
    }
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 6) return '夜深了';
    if (h < 12) return '早上好';
    if (h < 18) return '下午好';
    return '晚上好';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_greeting)),
      body: RefreshIndicator(
        onRefresh: () => _loadAll(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 168),
          children: [
            _quickEntries(context),
            _dailySection(context),
            _playlistSection(context),
            _toplistSection(context),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(Spacing.s16),
                child: Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.outline),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _quickEntries(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entries = <(IconData, String, VoidCallback)>[
      (
        Icons.rocket_outlined,
        '每日推荐',
        () =>
            Navigator.of(context)
                .push(AppPageRoute(builder: (_) => const DailyPage())),
      ),
      (
        Icons.emoji_events_outlined,
        '排行榜',
        () =>
            Navigator.of(context)
                .push(AppPageRoute(builder: (_) => const RankingPage())),
      ),
      (
        Icons.podcasts_outlined,
        '电台',
        () =>
            Navigator.of(context)
                .push(AppPageRoute(builder: (_) => const RadioPage())),
      ),
      (
        Icons.cloud_outlined,
        '云盘',
        () =>
            Navigator.of(context)
                .push(AppPageRoute(builder: (_) => const CloudPage())),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.s16,
        Spacing.s8,
        Spacing.s16,
        0,
      ),
      child: Row(
        children: [
          for (final (icon, label, onTap) in entries)
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.s8),
                  child: Column(
                    children: [
                      Icon(icon, size: 22, color: cs.primary),
                      const SizedBox(height: Spacing.s4),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: cs.onSurface),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dailySection(BuildContext context) {
    if (_loading && _daily.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 40),
        child: LoadingState(),
      );
    }
    if (_daily.isEmpty || _daily.every((s) => s.id == 0)) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: '每日推荐'),
        SizedBox(
          height: 148,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
            itemCount: math.min(_daily.length, 10),
            separatorBuilder: (_, _) => const SizedBox(width: Spacing.s12),
            itemBuilder: (context, i) {
              final s = _daily[i];
              return GestureDetector(
                onTap: () => context.player.playQueue(_daily, start: i),
                onLongPress: () => SongActions.show(
                  context,
                  s,
                  contextSongs: _daily,
                  startIndex: i,
                ),
                child: _DailyCard(song: s),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _playlistSection(BuildContext context) {
    if (_playlists.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: '推荐歌单'),
        SizedBox(
          height: PlaylistCard.heightOf(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
            itemCount: math.min(_playlists.length, 20),
            separatorBuilder: (_, _) => const SizedBox(width: Spacing.s12),
            itemBuilder: (context, i) => PlaylistCard(
              playlist: _playlists[i],
              onTap: () => _openPlaylist(_playlists[i]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _toplistSection(BuildContext context) {
    if (_toplists.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: '排行榜'),
        SizedBox(
          height: PlaylistCard.heightOf(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
            itemCount: math.min(_toplists.length, 10),
            separatorBuilder: (_, _) => const SizedBox(width: Spacing.s12),
            itemBuilder: (context, i) => PlaylistCard(
              playlist: _toplists[i],
              onTap: () => _openPlaylist(_toplists[i]),
            ),
          ),
        ),
      ],
    );
  }

  void _openPlaylist(Playlist p) {
    Navigator.of(context)
        .push(AppPageRoute(builder: (_) => PlaylistDetailPage(playlist: p)));
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints.tightFor(width: 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CoverImage(url: song.picUrl, size: 96, radius: AppRadius.md),
          const SizedBox(height: Spacing.s4),
          Text(
            song.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            song.artistText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
