import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';

/// 电台页：推荐电台列表 + 节目列表。
class RadioPage extends StatefulWidget {
  const RadioPage({super.key, this.initialShow});

  final RadioShow? initialShow;

  @override
  State<RadioPage> createState() => _RadioPageState();
}

class _RadioPageState extends State<RadioPage> {
  List<RadioShow> _shows = [];
  List<RadioProgram> _programs = [];
  RadioShow? _selected;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialShow != null) {
      _selected = widget.initialShow;
      _loadPrograms(widget.initialShow!.id);
      // 后台静默拉取电台列表，保证「返回」能回到有数据的列表而非空白。
      _loadShowsSilently();
    } else {
      _load();
    }
  }

  /// 静默加载推荐电台列表（不触碰节目视图的 loading/error 状态）。
  Future<void> _loadShowsSilently() async {
    try {
      final shows = await context.client.radioRecommend(limit: 30);
      if (mounted) setState(() => _shows = shows);
    } catch (_) {
      // 静默失败：用户返回列表时可通过 _load 重试。
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _shows = await context.client.radioRecommend(limit: 30);
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadPrograms(int radioId) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _programs = await context.client.radioPrograms(radioId);
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final hasShow = _selected != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(hasShow ? _selected!.name : '电台'),
        // 返回按钮放在左侧（leading），语义是「回到电台列表」，
        // 而非放到 actions 右侧（不符合直觉且与系统返回混淆）。
        leading: hasShow
            ? BackButton(onPressed: () => _backToShows())
            : null,
      ),
      body: _loading
          ? const LoadingState()
          : _error != null
          ? ErrorState(
              message: _error!,
              onRetry: hasShow ? () => _loadPrograms(_selected!.id) : _load,
            )
          : hasShow
          ? _programList(context)
          : _showList(context),
    );
  }

  void _backToShows() {
    setState(() {
      _selected = null;
      _programs = [];
      _error = null;
    });
  }

  Widget _showList(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_shows.isEmpty) {
      return const EmptyState(text: '暂无推荐电台');
    }
    return ListView(
      children: [
        for (final s in _shows)
          ListTile(
            leading: CoverImage(url: s.picUrl, size: 56, radius: AppRadius.md),
            title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              s.desc.isEmpty ? '电台' : s.desc,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            onTap: () => setState(() {
              _selected = s;
              _loadPrograms(s.id);
            }),
          ),
      ],
    );
  }

  Widget _programList(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_programs.isEmpty) return const EmptyState(text: '暂无节目');
    return ListView(
      children: [
        for (var i = 0; i < _programs.length; i++)
          ListTile(
            leading: Text(
              '${i + 1}',
              style: TextStyle(color: cs.outline, fontSize: 16),
            ),
            title: Text(
              _programs[i].name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: _programs[i].artist.isNotEmpty
                ? Text(
                    _programs[i].artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  )
                : Text(
                    formatMs(_programs[i].duration),
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  ),
            trailing: Icon(Icons.play_circle_outline, color: cs.primary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            onTap: () => _playProgram(i),
          ),
      ],
    );
  }

  Future<void> _playProgram(int i) async {
    final prog = _programs[i];
    if (prog.songId <= 0) {
      _snack('暂无法获取节目音频');
      return;
    }
    try {
      final url = await context.client.songUrl(
        prog.songId,
        br: context.settings.quality,
      );
      if (!mounted) return;
      if (url == null) {
        _snack('暂无法获取节目音频');
        return;
      }
      final song = Song(
        id: prog.songId,
        name: prog.name,
        artists: prog.artist.isNotEmpty ? [prog.artist] : ['电台节目'],
        picUrl: prog.picUrl.isNotEmpty
            ? prog.picUrl
            : (_selected?.picUrl ?? ''),
        duration: prog.duration,
        playUrl: url,
      );
      context.player.playQueue([song]);
    } catch (e) {
      if (mounted) _snack('播放失败：$e');
    }
  }

  void _snack(String msg) {
    showAppSnackBar(context, msg);
  }
}
