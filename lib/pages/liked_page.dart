import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';
import 'login_page.dart';

/// 收藏的歌曲（需要登录）。
class LikedPage extends StatefulWidget {
  const LikedPage({super.key});

  @override
  State<LikedPage> createState() => _LikedPageState();
}

class _LikedPageState extends State<LikedPage> {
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
      _error = '收藏列表需要登录后使用';
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      _songs = await context.client.likedSongs();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('喜欢的音乐')),
      body: _loading
          ? const LoadingState()
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.favorite_border, size: 56, color: cs.outline),
                      const SizedBox(height: Spacing.s16),
                      Text(_error!),
                      if (!context.auth.isLoggedIn) ...[
                        const SizedBox(height: Spacing.s16),
                        FilledButton(
                          onPressed: () async {
                            await Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => const LoginPage()));
                            if (mounted) _load();
                          },
                          child: const Text('去登录'),
                        ),
                      ] else ...[
                        const SizedBox(height: Spacing.s16),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('重试'),
                        ),
                      ],
                    ],
                  ),
                )
              : _songs.isEmpty
                  ? RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 120),
                          EmptyState(
                              icon: Icons.favorite_border,
                              text: '还没有收藏的歌曲'),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: StaggeredListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Spacing.s16,
                                Spacing.s8, Spacing.s16, Spacing.s8),
                            child: Row(
                              children: [
                                FilledButton.icon(
                                  onPressed: () =>
                                      context.player.playQueue(_songs),
                                  icon:
                                      const Icon(Icons.play_arrow, size: 18),
                                  label: Text('播放全部 ${_songs.length}'),
                                ),
                              ],
                            ),
                          ),
                          for (var i = 0; i < _songs.length; i++)
                            SongTile(
                              song: _songs[i],
                              index: i + 1,
                              onTap: () =>
                                  context.player.playQueue(_songs, start: i),
                              onLongPress: () => SongActions.show(
                                  context, _songs[i],
                                  contextSongs: _songs, startIndex: i),
                            ),
                        ],
                      ),
                    ),
    );
  }
}
