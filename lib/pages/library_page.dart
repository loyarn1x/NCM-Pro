import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../../core/state/auth_controller.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import 'cloud_page.dart';
import 'downloads_page.dart';
import 'history_page.dart';
import 'liked_page.dart';
import 'local_playlist_detail_page.dart';
import 'playlist_detail_page.dart';

/// 音乐库：我的歌单（本地+网易）/ 喜欢 / 历史 / 下载 / 云盘。
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  List<Map<String, dynamic>> _local = [];
  List<Playlist> _remote = [];
  bool _loading = true;
  String? _remoteError;
  AuthController? _auth;
  bool _wasLoggedIn = false;

  @override
  void initState() {
    super.initState();
    // 首帧后再读 Inherited 服务，避免在 initState 中建立依赖。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 登录/退出后自动重新拉取网易云歌单。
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
      _load();
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }

  Future<void> _load() async {
    _local = context.storage.localPlaylists;
    _remote = [];
    _remoteError = null;
    final auth = context.auth;
    if (auth.isLoggedIn) {
      try {
        _remote = await context.client.myPlaylists();
      } catch (e) {
        _remoteError = e.toString();
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('音乐库'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '新建本地歌单',
            onPressed: () => _createLocalPlaylist(context),
          ),
          const SizedBox(width: Spacing.s8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            // 快捷入口
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
              child: Row(
                children: [
                  _entry(context, Icons.favorite_border, '喜欢',
                      () => _push(context, const LikedPage())),
                  _entry(context, Icons.history, '历史',
                      () => _push(context, const HistoryPage())),
                  _entry(context, Icons.download_outlined, '下载',
                      () => _push(context, const DownloadsPage())),
                  _entry(context, Icons.cloud_outlined, '云盘',
                      () => _push(context, const CloudPage())),
                ],
              ),
            ),
            const SizedBox(height: Spacing.s16),
            SectionHeader(
              title: '我的歌单',
              action: '刷新',
              onAction: _load,
            ),
            if (_remoteError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    Spacing.s16, 0, Spacing.s16, Spacing.s8),
                child: Text(
                  '网易云歌单加载失败：$_remoteError',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: cs.error),
                ),
              ),
            if (_loading && _local.isEmpty && _remote.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: LoadingState(),
              )
            else if (_local.isEmpty && _remote.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
                child: EmptyState(
                  icon: Icons.library_music_outlined,
                  text: '还没有歌单，点右上角 + 新建本地歌单\n登录后可显示网易云歌单',
                ),
              )
            else
              StaggeredList(
                children: [
                  // 本地歌单
                  for (final pl in _local)
                    ListTile(
                      leading: const Icon(Icons.queue_music),
                      title: Text(pl['name'] as String? ?? ''),
                      subtitle: Text(
                          '本地 · ${(pl['tracks'] as List?)?.length ?? 0} 首',
                          style: Theme.of(context).textTheme.bodySmall),
                      trailing: PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant),
                        onSelected: (v) => _localMenu(v, pl),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'rename', child: Text('重命名')),
                          PopupMenuItem(value: 'delete', child: Text('删除')),
                        ],
                      ),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md)),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => LocalPlaylistDetailPage(localId: (pl['id'] as num).toInt()))),
                    ),
                  // 网易歌单
                  for (final p in _remote)
                    ListTile(
                      leading: CoverImage(url: p.picUrl, size: 48, radius: AppRadius.sm),
                      title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('网易云 · ${p.trackCount} 首',
                          style: Theme.of(context).textTheme.bodySmall),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md)),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PlaylistDetailPage(playlist: p))),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _entry(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: Spacing.s4),
          padding: const EdgeInsets.symmetric(vertical: Spacing.s16),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            children: [
              Icon(icon, color: cs.primary),
              const SizedBox(height: Spacing.s8),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Future<void> _createLocalPlaylist(BuildContext context) async {
    final storage = context.storage;
    final name = await _inputName(context, '新建歌单名称', '我的歌单');
    if (name == null || name.isEmpty || !mounted) return;
    final list = [
      ...storage.localPlaylists,
      {
        'id': DateTime.now().millisecondsSinceEpoch,
        'name': name,
        'created': DateTime.now().toIso8601String(),
        'tracks': [],
      },
    ];
    await storage.saveLocalPlaylists(list);
    if (!mounted) return;
    await _load();
    if (mounted && context.mounted) _snack(context, '已创建「$name」');
  }

  Future<void> _localMenu(String action, Map<String, dynamic> pl) async {
    final storage = context.storage;
    if (action == 'rename') {
      final name =
          await _inputName(context, '重命名歌单', pl['name'] as String? ?? '');
      if (name == null || name.isEmpty || !mounted) return;
      final list = storage.localPlaylists.map((e) {
        final m = Map<String, dynamic>.from(e);
        if (m['id'] == pl['id']) m['name'] = name;
        return m;
      }).toList();
      await storage.saveLocalPlaylists(list);
      if (mounted) await _load();
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('删除歌单'),
          content: Text('确定删除「${pl['name']}」？歌内歌曲不会被删除。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await storage.saveLocalPlaylists(
          storage.localPlaylists.where((e) => e['id'] != pl['id']).toList());
      if (!mounted) return;
      await _load();
      if (mounted) _snack(context, '已删除');
    }
  }

  Future<String?> _inputName(BuildContext context, String title, String value) {
    final ctrl = TextEditingController(text: value);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('确定')),
        ],
      ),
    );
  }

  void _snack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }
}
