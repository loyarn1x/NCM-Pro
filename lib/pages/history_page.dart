import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';

/// 播放历史（本地记录）。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Song> _songs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _songs = context.storage.history.map(Song.fromJson).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('播放历史'),
        actions: [
          if (_songs.isNotEmpty)
            TextButton(
              onPressed: _confirmClear,
              child: Text('清空', style: TextStyle(color: cs.outline)),
            ),
        ],
      ),
      body: _songs.isEmpty
          ? const EmptyState(icon: Icons.history, text: '暂无播放记录')
          : StaggeredListView(
              children: [
                for (var i = 0; i < _songs.length; i++)
                  SongTile(
                    song: _songs[i],
                    index: i + 1,
                    onTap: () => context.player.playQueue(_songs, start: i),
                    onLongPress: () => SongActions.show(
                      context,
                      _songs[i],
                      contextSongs: _songs,
                      startIndex: i,
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('清空播放历史'),
        content: const Text('确定清空全部播放历史吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.storage.clearHistory();
    if (mounted) _load();
  }
}
