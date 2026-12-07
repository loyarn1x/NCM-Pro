import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/audio/lyrics.dart';
import '../../core/net/netease_client.dart';
import '../../core/net/models.dart';
import '../../app_services.dart';

/// 歌词视图的两种样式。
enum LyricsStyle {
  /// 沉浸式中央放大渐变（新设计）。
  hero,

  /// 经典滚动列表（旧样式，保留备用）。
  classic,
}

/// 歌词展示：自动拉取 + 随进度滚动对齐当前行。
class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.songId,
    required this.position,
    this.scrollController,
    this.style = LyricsStyle.hero,
    this.song,
  });

  final int songId;
  final Duration position;
  final ScrollController? scrollController;
  final LyricsStyle style;
  final Song? song;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  ParsedLyric? _parsed;
  bool _loading = true;
  String? _error;
  bool _userScrolling = false;
  DateTime? _lastAutoScroll;

  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.scrollController ?? ScrollController();
    _fetch();
  }

  @override
  void didUpdateWidget(LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.songId != widget.songId) {
      _parsed = null;
      _loading = true;
      _error = null;
      _fetch();
    }
    // 位置变化 → 自动滚动对齐
    if (oldWidget.position != widget.position) {
      _autoScroll();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onManualScroll);
    if (widget.scrollController == null) _controller.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final client = AppServices.instance.client;
      final data = await client.lyric(widget.songId);
      final parsed = LyricParser.parse(
        raw: data.raw,
        trans: data.trans,
        yrc: data.yrc,
      );
      if (!mounted) return;
      setState(() {
        _parsed = parsed;
        _loading = false;
      });
      // 首帧后滚动到当前行
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _autoScroll(force: true);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '歌词加载失败';
        _loading = false;
      });
    }
  }

  void _onManualScroll() {
    _userScrolling = true;
    _lastAutoScroll = null;
  }

  void _autoScroll({bool force = false}) {
    final parsed = _parsed;
    if (parsed == null || parsed.isEmpty || !_controller.hasClients) return;

    // 用户手动滚动后 3 秒内不自动对齐
    if (!force && _userScrolling) {
      final now = DateTime.now();
      if (_lastAutoScroll != null &&
          now.difference(_lastAutoScroll!).inMilliseconds < 3000) return;
      _userScrolling = false;
    }

    final idx = parsed.currentIndexAt(widget.position.inMilliseconds / 1000.0);
    if (idx < 0) return;

    // 估算每行高度（hero 左对齐样式：主行 + 翻译 + padding ≈ 64）
    const lineHeight = 64.0;
    final viewportCenter = _controller.position.viewportDimension / 2;
    final targetOffset = idx * lineHeight - viewportCenter + lineHeight / 2;
    final clamped = targetOffset.clamp(
      _controller.position.minScrollExtent,
      _controller.position.maxScrollExtent,
    );

    _lastAutoScroll = DateTime.now();
    _controller.animateTo(
      clamped,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white54),
      );
    }
    if (_error != null || _parsed == null || _parsed!.isEmpty) {
      return Center(
        child: Text(
          _error ?? '暂无歌词',
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }

    final idx = _parsed!.currentIndexAt(widget.position.inMilliseconds / 1000.0);

    if (widget.style == LyricsStyle.hero) {
      return _buildHero(idx);
    }
    return _buildClassic(idx);
  }

  // ═══ Hero 样式：左对齐渐变（Apple Music 风格，参考图2）═══

  Widget _buildHero(int currentIdx) {
    final lines = _parsed!.lines;
    return Listener(
      onPointerMove: (_) => _userScrolling = true,
      child: ListView.builder(
        controller: _controller,
        padding: const EdgeInsets.symmetric(
          vertical: 110,
          horizontal: 24,
        ),
        itemCount: lines.length,
        itemBuilder: (context, i) {
          final line = lines[i];
          final distance = (i - currentIdx).abs();
          return _HeroLine(
            line: line,
            distance: distance,
            isCurrent: i == currentIdx,
          );
        },
      ),
    );
  }

  // ═══ Classic 样式（保留）═══

  Widget _buildClassic(int currentIdx) {
    final lines = _parsed!.lines;
    return ListView.builder(
      controller: _controller,
      padding: const EdgeInsets.symmetric(vertical: 200, horizontal: 24),
      itemCount: lines.length,
      itemBuilder: (context, i) {
        final line = lines[i];
        final current = i == currentIdx;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            line.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: current ? Colors.white : Colors.white54,
              fontSize: current ? 16 : 14,
              fontWeight: current ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Hero 单行：根据距离计算字号/透明度
// ═══════════════════════════════════════════════════════════════════════════

class _HeroLine extends StatelessWidget {
  const _HeroLine({
    required this.line,
    required this.distance,
    required this.isCurrent,
  });

  final LyricLine line;
  final int distance;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    // 距离 → 字号/透明度（参考图2：当前行最大加粗，向两侧递减）
    // d0: 30 w800 1.0 / d1: 26 w700 0.85 / d2: 22 w600 0.65
    // d3: 18 w500 0.45 / d4+: 16 w400 0.30
    const sizeTable = [30.0, 26.0, 22.0, 18.0, 16.0];
    const alphaTable = [1.0, 0.85, 0.65, 0.45, 0.30];
    const weightTable = [
      FontWeight.w800,
      FontWeight.w700,
      FontWeight.w600,
      FontWeight.w500,
      FontWeight.w400,
    ];

    final d = distance.clamp(0, 4);
    final fontSize = sizeTable[d];
    final alpha = alphaTable[d];
    final fontWeight = weightTable[d];

    final text = line.text.trim();
    if (text.isEmpty) return const SizedBox(height: 16);

    // 翻译：当前行及相邻行有翻译就显示（参考图2 当前行与次行都有翻译）
    final showTrans =
        distance <= 2 && line.trans != null && line.trans!.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (line.chars != null && isCurrent)
            _YrcHighlightText(
              line: line,
              fontSize: fontSize,
              alpha: alpha,
              fontWeight: fontWeight,
            )
          else
            Text(
              text,
              textAlign: TextAlign.left,
              style: TextStyle(
                color: Colors.white.withValues(alpha: alpha),
                fontSize: fontSize,
                fontWeight: fontWeight,
                height: 1.2,
              ),
            ),
          if (showTrans)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                line.trans!.trim(),
                textAlign: TextAlign.left,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: alpha * 0.75),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// YRC 逐词高亮（当前行才启用）
// ═══════════════════════════════════════════════════════════════════════════

class _YrcHighlightText extends StatelessWidget {
  const _YrcHighlightText({
    required this.line,
    required this.fontSize,
    required this.alpha,
    required this.fontWeight,
  });

  final LyricLine line;
  final double fontSize;
  final double alpha;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final posSec = player.position.inMilliseconds / 1000.0;
    final chars = line.chars!;

    // 找出当前正在唱的词
    StringBuffer buffer = StringBuffer();
    final spans = <TextSpan>[];
    double? lastStart;

    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      final nextStart = i + 1 < chars.length ? chars[i + 1].time : c.time + 0.5;
      final singing = posSec >= c.time && posSec < nextStart;
      spans.add(
        TextSpan(
          text: c.ch,
          style: TextStyle(
            color: singing
                ? Colors.white.withValues(alpha: 1.0)
                : Colors.white.withValues(alpha: alpha * 0.5),
            fontSize: fontSize,
            fontWeight: fontWeight,
          ),
        ),
      );
      lastStart = c.time;
    }

    buffer.clear();
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.left,
    );
  }
}
