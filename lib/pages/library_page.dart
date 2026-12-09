import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../../core/state/auth_controller.dart';
import '../ui/motion/app_page_route.dart';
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
            tooltip: '新建歌单',
            onPressed: _showCreateSheet,
          ),
          const SizedBox(width: Spacing.s8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 168),
          children: [
            // 快捷入口
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
              child: Row(
                children: [
                  _entry(
                    context,
                    Icons.favorite_border,
                    '喜欢',
                    () => _push(context, const LikedPage()),
                  ),
                  _entry(
                    context,
                    Icons.history,
                    '历史',
                    () => _push(context, const HistoryPage()),
                  ),
                  _entry(
                    context,
                    Icons.download_outlined,
                    '下载',
                    () => _push(context, const DownloadsPage()),
                  ),
                  _entry(
                    context,
                    Icons.cloud_outlined,
                    '云盘',
                    () => _push(context, const CloudPage()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.s16),
            SectionHeader(title: '我的歌单', action: '刷新', onAction: _load),
            if (_remoteError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.s16,
                  0,
                  Spacing.s16,
                  Spacing.s8,
                ),
                child: Text(
                  '网易云歌单加载失败：$_remoteError',
                  style: Theme.of(context).textTheme.bodySmall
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
                        [
                          '本地 · ${(pl['tracks'] as List?)?.length ?? 0} 首',
                          if ((pl['desc'] as String? ?? '').isNotEmpty)
                            pl['desc'] as String,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      trailing: PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant),
                        onSelected: (v) => _localMenu(v, pl),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('编辑信息')),
                          PopupMenuItem(value: 'delete', child: Text('删除歌单')),
                        ],
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      onTap: () async {
                        await Navigator.of(context).push(
                          AppPageRoute(
                            builder: (_) => LocalPlaylistDetailPage(
                              localId: (pl['id'] as num).toInt(),
                            ),
                          ),
                        );
                        // 返回后刷新，同步可能发生的编辑/删除/歌曲数量变化。
                        if (mounted) _load();
                      },
                    ),
                  // 网易歌单
                  for (final p in _remote)
                    ListTile(
                      leading: CoverImage(
                        url: p.picUrl,
                        size: 48,
                        radius: AppRadius.sm,
                      ),
                      title: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '网易云 · ${p.trackCount} 首',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      trailing: p.specialType == 5
                          ? null
                          : PopupMenuButton<String>(
                              icon: Icon(
                                Icons.more_vert,
                                color: cs.onSurfaceVariant,
                              ),
                              onSelected: (v) => _remoteMenu(v, p),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('编辑信息'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('删除歌单'),
                                ),
                              ],
                            ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      onTap: () => Navigator.of(context).push(
                        AppPageRoute(
                          builder: (_) => PlaylistDetailPage(playlist: p),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _entry(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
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
    Navigator.of(context).push(AppPageRoute(builder: (_) => page));
  }

  Future<void> _showCreateSheet() async {
    final loggedIn = context.auth.isLoggedIn;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) {
        final cs = Theme.of(sheetCtx).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(Spacing.s16),
                child: Text(
                  '新建歌单',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: Icon(Icons.queue_music, color: cs.primary),
                title: const Text('本地歌单'),
                subtitle: const Text('保存在本机'),
                onTap: () => Navigator.pop(sheetCtx, 'local'),
              ),
              ListTile(
                leading: Icon(Icons.cloud_outlined, color: cs.primary),
                title: const Text('网易云歌单'),
                subtitle: Text(loggedIn ? '同步到当前账号' : '需要登录后使用'),
                enabled: loggedIn,
                onTap: loggedIn
                    ? () => Navigator.pop(sheetCtx, 'remote')
                    : null,
              ),
              const SizedBox(height: Spacing.s8),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    if (choice == 'local') {
      await _createLocalPlaylist();
    } else {
      await _createRemotePlaylist();
    }
  }

  Future<void> _createLocalPlaylist() async {
    final info = await _playlistInfoDialog(title: '新建本地歌单', name: '我的歌单');
    if (info == null || info.name.isEmpty || !mounted) return;
    final storage = context.storage;
    final list = [
      ...storage.localPlaylists,
      {
        'id': DateTime.now().millisecondsSinceEpoch,
        'name': info.name,
        'desc': info.desc,
        'created': DateTime.now().toIso8601String(),
        'tracks': [],
      },
    ];
    await storage.saveLocalPlaylists(list);
    if (!mounted) return;
    await _load();
    if (mounted) showAppSnackBar(context, '已创建「${info.name}」');
  }

  Future<void> _createRemotePlaylist() async {
    final info = await _playlistInfoDialog(title: '新建网易云歌单', name: '我的歌单');
    if (info == null || info.name.isEmpty || !mounted) return;
    final client = context.client;
    try {
      final id = await client.createPlaylist(info.name, desc: info.desc);
      if (id <= 0) throw StateError('创建接口未返回歌单 ID');
      if (info.desc.isNotEmpty) {
        // 创建接口对简介支持不稳定，成功后补一次简介写入。
        try {
          await client.updatePlaylistDesc(id, info.desc);
        } catch (_) {}
      }
      if (!mounted) return;
      await _load();
      if (mounted) showAppSnackBar(context, '已创建「${info.name}」');
    } catch (e) {
      if (mounted) showAppSnackBar(context, '创建失败：$e');
    }
  }

  Future<void> _localMenu(String action, Map<String, dynamic> pl) async {
    final storage = context.storage;
    if (action == 'edit') {
      final info = await _playlistInfoDialog(
        title: '编辑歌单信息',
        name: pl['name'] as String? ?? '',
        desc: pl['desc'] as String? ?? '',
      );
      if (info == null || info.name.isEmpty || !mounted) return;
      final list = storage.localPlaylists.map((e) {
        final m = Map<String, dynamic>.from(e);
        if (m['id'] == pl['id']) {
          m['name'] = info.name;
          m['desc'] = info.desc;
        }
        return m;
      }).toList();
      await storage.saveLocalPlaylists(list);
      if (!mounted) return;
      await _load();
      if (mounted) showAppSnackBar(context, '已更新歌单信息');
    } else if (action == 'delete') {
      final ok = await _confirmDelete(pl['name'] as String? ?? '');
      if (ok != true || !mounted) return;
      await storage.saveLocalPlaylists(
        storage.localPlaylists.where((e) => e['id'] != pl['id']).toList(),
      );
      if (!mounted) return;
      await _load();
      if (mounted) showAppSnackBar(context, '已删除歌单');
    }
  }

  Future<void> _remoteMenu(String action, Playlist pl) async {
    if (action == 'edit') {
      final info = await _playlistInfoDialog(
        title: '编辑歌单信息',
        name: pl.name,
        desc: pl.desc,
      );
      if (info == null || info.name.isEmpty || !mounted) return;
      final client = context.client;
      try {
        if (info.name != pl.name) {
          await client.renamePlaylist(pl.id, info.name);
        }
        if (info.desc != pl.desc) {
          await client.updatePlaylistDesc(pl.id, info.desc);
        }
        if (!mounted) return;
        await _load();
        if (mounted) showAppSnackBar(context, '已更新歌单信息');
      } catch (e) {
        if (mounted) showAppSnackBar(context, '更新失败：$e');
      }
    } else if (action == 'delete') {
      final ok = await _confirmDelete(pl.name);
      if (ok != true || !mounted) return;
      try {
        await context.client.deletePlaylist(pl.id);
        if (!mounted) return;
        await _load();
        if (mounted) showAppSnackBar(context, '已删除歌单');
      } catch (e) {
        if (mounted) showAppSnackBar(context, '删除失败：$e');
      }
    }
  }

  Future<bool?> _confirmDelete(String name) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除歌单'),
        content: Text('确定删除「$name」？歌内歌曲不会被删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  Future<_PlaylistInfo?> _playlistInfoDialog({
    required String title,
    required String name,
    String desc = '',
  }) {
    return showDialog<_PlaylistInfo>(
      context: context,
      builder: (_) => _PlaylistInfoDialog(title: title, name: name, desc: desc),
    );
  }
}

/// 控制器随对话框自身销毁，避免退场动画期间仍引用已 dispose 的控制器。
class _PlaylistInfoDialog extends StatefulWidget {
  const _PlaylistInfoDialog({
    required this.title,
    required this.name,
    required this.desc,
  });

  final String title;
  final String name;
  final String desc;

  @override
  State<_PlaylistInfoDialog> createState() => _PlaylistInfoDialogState();
}

class _PlaylistInfoDialogState extends State<_PlaylistInfoDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  late final TextEditingController _desc = TextEditingController(
    text: widget.desc,
  );

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(labelText: '歌单名称'),
          ),
          const SizedBox(height: Spacing.s8),
          TextField(
            controller: _desc,
            minLines: 2,
            maxLines: 4,
            maxLength: 200,
            decoration: const InputDecoration(labelText: '简介（可选）'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _PlaylistInfo(name: _name.text.trim(), desc: _desc.text.trim()),
          ),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _PlaylistInfo {
  const _PlaylistInfo({required this.name, required this.desc});

  final String name;
  final String desc;
}
