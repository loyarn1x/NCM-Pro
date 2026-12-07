import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/motion/app_page_route.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';
import 'login_page.dart';

/// 每日推荐独立页面：完整歌曲列表 + 播放全部。
class DailyPage extends StatefulWidget {
  const DailyPage({super.key});

  @override
  State<DailyPage> createState() => _DailyPageState();
}

class _DailyPageState extends State<DailyPage> {
  List<Song> _songs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    if (!context.auth.isLoggedIn) {
      _songs = const [];
      _error = '每日推荐需要登录后使用';
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      _songs = await context.client.dailyRecommend(allowFallback: false);
      if (_songs.isEmpty) _error = '今日暂无推荐，稍后再试';
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('每日推荐')),
      body: _loading
          ? const LoadingState()
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.rocket_outlined, size: 56, color: cs.outline),
                  const SizedBox(height: Spacing.s16),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (!context.auth.isLoggedIn) ...[
                    const SizedBox(height: Spacing.s16),
                    FilledButton(
                      onPressed: () async {
                        await Navigator.of(
                          context,
                        ).push(AppPageRoute(builder: (_) => const LoginPage()));
                        if (mounted) _load();
                      },
                      child: const Text('去登录'),
                    ),
                  ] else ...[
                    const SizedBox(height: Spacing.s16),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ],
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: StaggeredListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.s16,
                      Spacing.s8,
                      Spacing.s16,
                      Spacing.s8,
                    ),
                    child: Row(
                      children: [
                        FilledButton.icon(
                          onPressed: () => context.player.playQueue(
                            _songs,
                            source: '每日推荐',
                          ),
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: Text('播放全部 ${_songs.length}'),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < _songs.length; i++)
                    SongTile(
                      song: _songs[i],
                      index: i + 1,
                      onTap: () => context.player.playQueue(
                            _songs,
                            start: i,
                            source: '每日推荐',
                          ),
                      onLongPress: () => SongActions.show(
                        context,
                        _songs[i],
                        contextSongs: _songs,
                        startIndex: i,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
