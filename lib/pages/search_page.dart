import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../../core/net/netease_client.dart';
import '../ui/motion/curves.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';
import 'playlist_detail_page.dart';
import 'radio_page.dart';

/// 搜索页：搜索历史 + 热门 + 分类结果（歌曲/歌单/歌手/电台）。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.autoFocus = false, this.search});

  final bool autoFocus;

  /// 可注入的搜索实现（测试用）；默认走 [NeteaseClient.search]。
  final Future<SearchResult> Function(String keyword)? search;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  late final _SearchCtrl _searchCtrl;
  _Tab _tab = _Tab.songs;
  List<Playlist> _recommended = [];
  List<Playlist> _toplists = [];
  bool _discoverLoading = true;
  bool _historyLoaded = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl = _SearchCtrl(
      widget.search ?? (kw) => AppServices.instance.client.search(kw),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _searchCtrl.history = context.storage.searchHistory;
      _searchCtrl.notify();
      _loadDiscover();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_historyLoaded) return;
    _historyLoaded = true;
    _searchCtrl.history = context.storage.searchHistory;
    _searchCtrl.notify();
  }

  /// 发现页内容：推荐歌单 + 排行榜（未搜索时展示）。
  Future<void> _loadDiscover() async {
    final client = context.client;
    var recommended = _recommended;
    var toplists = _toplists;
    try {
      recommended = await client.personalized(limit: 12);
    } catch (_) {}
    try {
      toplists = await client.toplist();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _recommended = recommended;
      _toplists = toplists;
      _discoverLoading = false;
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _doSearch([String? keyword]) async {
    final kw = (keyword ?? _ctrl.text).trim();
    if (kw.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('请输入搜索关键词'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    // 从历史词/歌手名进入时，同步输入框内容。
    if (_ctrl.text != kw) {
      _ctrl.value = TextEditingValue(
        text: kw,
        selection: TextSelection.collapsed(offset: kw.length),
      );
    }
    setState(() => _tab = _Tab.songs);
    // 先发起搜索，历史落盘不能阻塞结果展示。
    _searchCtrl.search(kw);
    try {
      await context.storage.pushSearchHistory(kw);
    } catch (_) {
      // 历史保存失败不影响搜索。
    }
    if (!mounted) return;
    setState(() {
      _searchCtrl.history = context.storage.searchHistory;
      _searchCtrl.notify();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: Spacing.s16),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: Spacing.s12),
                            Icon(
                              Icons.search,
                              size: 18,
                              color: cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: Spacing.s8),
                            Expanded(
                              child: TextField(
                                controller: _ctrl,
                                autofocus: widget.autoFocus,
                                textInputAction: TextInputAction.search,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => _doSearch(),
                                style: Theme.of(context).textTheme.bodyMedium,
                                decoration: const InputDecoration(
                                  hintText: '搜索歌曲 / 歌手 / 歌单 / 电台',
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                ),
                              ),
                            ),
                            if (_ctrl.text.isNotEmpty)
                              IconButton(
                                icon: Icon(
                                  Icons.close,
                                  size: 18,
                                  color: cs.outline,
                                ),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                onPressed: () {
                                  _ctrl.clear();
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            else
                              const SizedBox(width: Spacing.s12),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Spacing.s8),
                    FilledButton(
                      onPressed: _doSearch,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.s16,
                        ),
                      ),
                      child: const Text('搜索'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Spacing.s16),
              Expanded(child: _body(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    // 必须把 active 判断放进 AnimatedBuilder 内部：
    // 之前在外层判断，搜索状态变化只通知了旧的 builder，页面不会切换，
    // 表现为点击搜索/历史词后毫无反应（再次输入触发 setState 才恢复）。
    return AnimatedBuilder(
      animation: _searchCtrl,
      builder: (context, _) {
        final ctrl = _searchCtrl;
        if (!ctrl.active) return _landing(context);
        if (ctrl.loading) return const LoadingState(text: '搜索中…');
        if (ctrl.error != null) {
          return ErrorState(
            message: ctrl.error!,
            onRetry: () => _doSearch(_ctrl.text),
          );
        }
        final r = ctrl.result;
        if (r == null) {
          return const EmptyState(text: '没有搜到相关结果');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tabs(context, r),
            const SizedBox(height: Spacing.s8),
            Expanded(child: _results(context, r)),
          ],
        );
      },
    );
  }

  Widget _landing(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _loadDiscover,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Spacing.s16, 0, Spacing.s16, 140),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '搜索历史',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (_searchCtrl.history.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    await context.storage.clearSearchHistory();
                    if (!mounted) return;
                    _searchCtrl.history = [];
                    _searchCtrl.notify();
                  },
                  child: Text('清空', style: TextStyle(color: cs.outline)),
                ),
            ],
          ),
          if (_searchCtrl.history.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.s16),
              child: Text(
                '暂无搜索历史',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.outline),
              ),
            )
          else
            Wrap(
              spacing: Spacing.s8,
              runSpacing: Spacing.s8,
              children: [
                for (final kw in _searchCtrl.history)
                  ChoiceChip(
                    label: Text(kw),
                    selected: false,
                    onSelected: (_) => _doSearch(kw),
                  ),
              ],
            ),
          if (_discoverLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Spacing.s24),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              ),
            ),
          if (_recommended.isNotEmpty) ...[
            const SizedBox(height: Spacing.s8),
            _sectionTitle(context, '推荐歌单'),
            SizedBox(
              height: PlaylistCard.heightOf(context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _recommended.length,
                separatorBuilder: (_, _) => const SizedBox(width: Spacing.s12),
                itemBuilder: (context, i) => PlaylistCard(
                  playlist: _recommended[i],
                  onTap: () => _openPlaylist(_recommended[i]),
                ),
              ),
            ),
          ],
          if (_toplists.isNotEmpty) ...[
            const SizedBox(height: Spacing.s8),
            _sectionTitle(context, '排行榜'),
            SizedBox(
              height: PlaylistCard.heightOf(context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _toplists.length,
                separatorBuilder: (_, _) => const SizedBox(width: Spacing.s12),
                itemBuilder: (context, i) => PlaylistCard(
                  playlist: _toplists[i],
                  onTap: () => _openPlaylist(_toplists[i]),
                ),
              ),
            ),
          ],
          if (!_discoverLoading && _recommended.isEmpty && _toplists.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.s24),
              child: Text(
                '发现内容加载失败，下拉刷新重试',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.outline),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: Spacing.s12),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  void _openPlaylist(Playlist p) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => PlaylistDetailPage(playlist: p)));
  }

  /// 计算当前有效的 Tab（结果里不存在的类别自动回退）。
  _Tab _effectiveTab(SearchResult r) {
    bool ok(_Tab t) {
      switch (t) {
        case _Tab.songs:
          return r.songs.isNotEmpty;
        case _Tab.playlists:
          return r.playlists.isNotEmpty;
        case _Tab.artists:
          return r.artists.isNotEmpty;
        case _Tab.radios:
          return r.radios.isNotEmpty;
      }
    }

    if (ok(_tab)) return _tab;
    for (final t in _Tab.values) {
      if (ok(t)) return t;
    }
    return _Tab.songs;
  }

  Widget _tabs(BuildContext context, SearchResult r) {
    final items = <(_Tab, String, int)>[
      if (r.songs.isNotEmpty) (_Tab.songs, '歌曲', r.songs.length),
      if (r.playlists.isNotEmpty) (_Tab.playlists, '歌单', r.playlists.length),
      if (r.artists.isNotEmpty) (_Tab.artists, '歌手', r.artists.length),
      if (r.radios.isNotEmpty) (_Tab.radios, '电台', r.radios.length),
    ];
    if (items.isEmpty) return const SizedBox(height: Spacing.s8);
    final tab = _effectiveTab(r);
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.s16),
        children: [
          for (final (t, label, count) in items)
            Padding(
              padding: const EdgeInsets.only(right: Spacing.s12),
              child: GestureDetector(
                onTap: () => setState(() => _tab = t),
                child: AnimatedContainer(
                  duration: MotionDur.fast,
                  curve: MotionCurve.standard,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.s12,
                    vertical: Spacing.s8,
                  ),
                  decoration: BoxDecoration(
                    color: tab == t
                        ? cs.secondaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '$label ($count)',
                    style: TextStyle(
                      color: tab == t
                          ? cs.onSecondaryContainer
                          : cs.onSurfaceVariant,
                      fontWeight: tab == t
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context, SearchResult r) {
    final tab = _effectiveTab(r);
    switch (tab) {
      case _Tab.songs:
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 140),
          itemCount: r.songs.length,
          itemBuilder: (context, i) {
            final s = r.songs[i];
            return SongTile(
              song: s,
              index: i + 1,
              onTap: () => context.player.playQueue(r.songs, start: i),
              onLongPress: () => SongActions.show(
                context,
                s,
                contextSongs: r.songs,
                startIndex: i,
              ),
            );
          },
        );
      case _Tab.playlists:
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 140),
          itemCount: r.playlists.length,
          itemBuilder: (context, i) {
            final p = r.playlists[i];
            return ListTile(
              leading: CoverImage(
                url: p.picUrl,
                size: 48,
                radius: AppRadius.sm,
              ),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${p.author.isNotEmpty ? p.author : '网易云音乐'} · ${p.trackCount} 首',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PlaylistDetailPage(playlist: p),
                ),
              ),
            );
          },
        );
      case _Tab.artists:
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 140),
          itemCount: r.artists.length,
          itemBuilder: (context, i) {
            final a = r.artists[i];
            final name = a['name'] as String? ?? '';
            final pic = httpsUrl(
              a['picUrl'] as String? ?? (a['pic'] as String? ?? ''),
            );
            final uid = (a['id'] as num?)?.toInt() ?? 0;
            return ListTile(
              leading: CoverImage(url: pic, size: 48, radius: 24),
              title: Text(name),
              subtitle: Text(
                '歌手',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              onTap: () => _doSearch(name),
              trailing: uid > 0
                  ? IconButton(
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () async {
                        try {
                          final res = await context.client.search(
                            name,
                            limit: 30,
                          );
                          if (res.songs.isNotEmpty && context.mounted) {
                            context.player.playQueue(res.songs);
                          }
                        } catch (_) {}
                      },
                    )
                  : null,
            );
          },
        );
      case _Tab.radios:
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 140),
          itemCount: r.radios.length,
          itemBuilder: (context, i) {
            final rsh = r.radios[i];
            return ListTile(
              leading: CoverImage(
                url: rsh.picUrl,
                size: 48,
                radius: AppRadius.sm,
              ),
              title: Text(
                rsh.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                rsh.desc,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => RadioPage(initialShow: rsh)),
              ),
            );
          },
        );
    }
  }
}

enum _Tab { songs, playlists, artists, radios }

class _SearchCtrl extends ChangeNotifier {
  _SearchCtrl(this._search);

  final Future<SearchResult> Function(String keyword) _search;

  List<String> history = [];
  bool active = false;
  bool loading = false;
  SearchResult? result;
  String? error;
  int _requestId = 0;
  bool _disposed = false;

  void notify() {
    if (!_disposed) notifyListeners();
  }

  void clear() {
    _requestId++;
    active = false;
    loading = false;
    result = null;
    error = null;
    notify();
  }

  Future<void> search(String kw) async {
    final id = ++_requestId;
    active = true;
    loading = true;
    result = null;
    error = null;
    notify();
    try {
      final r = await _search(kw);
      if (id != _requestId || _disposed) return;
      result = r;
    } catch (e) {
      if (id != _requestId || _disposed) return;
      error = e.toString();
    }
    loading = false;
    notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
