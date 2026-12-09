import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../ui/motion/curves.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/frost.dart';

/// 底部迷你播放条（磨砂），点击展开播放页。
class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key, this.blurEnabled = true});

  /// 转场动画期间传 false：backdrop blur 每帧重采样会白闪。
  final bool blurEnabled;

  /// 封面节点：播放页大封面入场衔接动画（CoverFly）的起点测量用。
  static final GlobalKey coverKey = GlobalKey();

  /// 整条节点：播放页 sheet 展开动画的起点矩形测量用。
  static final GlobalKey barKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: player,
      builder: (context, _) {
        final song = player.current;
        if (song == null) return const SizedBox.shrink();
        final total = player.duration.inMilliseconds;
        final progress = total > 0
            ? (player.position.inMilliseconds / total).clamp(0.0, 1.0)
            : 0.0;
        return Frost(
          key: MiniPlayerBar.barKey,
          radius: AppRadius.md,
          sigma: 30,
          enabled: blurEnabled,
          child: SizedBox(
            height: 64,
            child: Stack(
              children: [
                Row(
                  children: [
                    const SizedBox(width: Spacing.s12),
                    CoverImage(
                        key: MiniPlayerBar.coverKey,
                        url: song.picUrl,
                        size: 44,
                        radius: AppRadius.sm),
                    const SizedBox(width: Spacing.s12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(song.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium),
                          Text(song.artistText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: player.isPlaying ? '暂停' : '播放',
                      icon: AnimatedSwitcher(
                        duration: MotionDur.fast,
                        child: Icon(
                          player.isPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_fill,
                          key: ValueKey(player.isPlaying),
                          size: 32,
                          color: cs.primary,
                        ),
                      ),
                      onPressed: player.togglePlay,
                    ),
                    IconButton(
                      tooltip: '下一首',
                      icon: Icon(Icons.skip_next, color: cs.onSurface),
                      onPressed: player.next,
                    ),
                    const SizedBox(width: Spacing.s4),
                  ],
                ),
                Positioned(
                  left: Spacing.s12,
                  right: Spacing.s12,
                  bottom: 0,
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular(AppRadius.sm),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 2,
                      backgroundColor: Colors.transparent,
                      color: cs.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}


