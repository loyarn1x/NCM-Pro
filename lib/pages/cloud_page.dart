import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import 'login_page.dart';

/// 云盘页：云盘音频文件列表，点击直接播放。
class CloudPage extends StatefulWidget {
  const CloudPage({super.key});

  @override
  State<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends State<CloudPage> {
  List<CloudFile> _files = [];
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
      _files = const [];
      _error = '云盘需要登录后使用';
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      _files = await context.client.cloudFiles();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('云盘')),
      body: _loading
          ? const LoadingState()
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_off_outlined, size: 56, color: cs.outline),
                      const SizedBox(height: Spacing.s16),
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: Spacing.s32),
                        child: Text(_error!, textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: Spacing.s16),
                      if (!context.auth.isLoggedIn)
                        FilledButton(
                          onPressed: () async {
                            await Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => const LoginPage()));
                            if (mounted) _load();
                          },
                          child: const Text('去登录'),
                        )
                      else
                        FilledButton(onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: StaggeredListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (_files.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 120),
                          child: EmptyState(
                              icon: Icons.cloud_outlined, text: '云盘暂无文件'),
                        ),
                      for (final f in _files)
                        ListTile(
                          leading: Icon(Icons.audio_file_outlined,
                              color: cs.primary),
                          title: Text(f.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${_fmtSize(f.size)}${f.duration > 0 ? ' · ${formatMs(f.duration)}' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md)),
                          onTap: () {
                            final songId = f.songId > 0 ? f.songId : f.id;
                            if (songId <= 0 && f.url.isEmpty) {
                              _snack(context, '文件链接不可用');
                              return;
                            }
                            context.player.playQueue([
                              Song(
                                id: songId,
                                name: f.name,
                                artists: const ['云盘'],
                                duration: f.duration,
                                playUrl: f.url.isNotEmpty ? f.url : null,
                              ),
                            ]);
                          },
                        ),
                    ],
                  ),
                ),
    );
  }

  String _fmtSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  void _snack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
          SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }
}
