import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import 'playlist_detail_page.dart';

/// 排行榜页：总榜列表。
class RankingPage extends StatefulWidget {
  const RankingPage({super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  List<Playlist> _lists = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _lists = await context.client.toplist();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('排行榜')),
      body: _loading
          ? const LoadingState()
          : _error != null
              ? ErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: StaggeredListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      for (var i = 0; i < _lists.length; i++)
                        Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: Spacing.s16, vertical: Spacing.s4),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: Spacing.s8),
                            leading: SizedBox(
                              width: 80,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 24,
                                    child: Text(
                                      '${i + 1}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: i < 3
                                            ? cs.primary
                                            : cs.outline,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: Spacing.s8),
                                  CoverImage(
                                      url: _lists[i].picUrl,
                                      size: 48,
                                      radius: AppRadius.sm),
                                ],
                              ),
                            ),
                            title: Text(_lists[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '更新 ${_lists[i].trackCount} 首',
                                style: Theme.of(context).textTheme.bodySmall),
                            trailing: const Icon(Icons.chevron_right),
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md)),
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => PlaylistDetailPage(
                                        playlist: _lists[i]))),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}
