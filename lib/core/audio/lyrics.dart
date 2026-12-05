import 'dart:convert';

/// 歌词解析：LRC（整句）/ LRCJSON / YRC（逐词，v1 端点格式）+ 翻译。
class CharTime {
  CharTime(this.ch, this.time);

  final String ch;
  final double time; // 秒
}

class LyricLine {
  LyricLine({required this.time, required this.text, this.trans, this.chars});

  final double time;
  final String text;
  final String? trans;

  /// 逐词时间（YRC 可用时填充；否则 null，退化为整句高亮）。
  final List<CharTime>? chars;
}

class ParsedLyric {
  ParsedLyric(this.lines);

  final List<LyricLine> lines;

  bool get isEmpty => lines.isEmpty;

  /// 当前时间所在行索引（-1 表示尚未开始）。
  int currentIndexAt(double t) {
    var lo = 0;
    var hi = lines.length - 1;
    var idx = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= t) {
        idx = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return idx;
  }
}

class LyricParser {
  /// 标准 LRC 时间戳：[mm:ss.xx] / [mm:ss:xx]
  static final _timeReg = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');

  /// v1 端点逐词格式：`[行起始ms,行时长ms](词起始ms,词时长ms,0)词 …`
  static final _yrcLineReg = RegExp(r'^\[(\d+),(\d+)\](.*)$');
  static final _yrcWordReg = RegExp(r'\((\d+),(\d+),\d+\)([^(]*)');

  /// 解析完整歌词（主歌词 + 翻译 + 逐词）。
  static ParsedLyric parse({
    required String raw,
    String trans = '',
    String yrc = '',
  }) {
    final transLines = _parseLrc(trans);
    final yrcLines = _parseYrc(yrc);

    final lines = <LyricLine>[];
    if (yrcLines.isNotEmpty) {
      // 逐词歌词最完整：直接用 YRC 构造行，避免主歌词缺失/仅含制作人信息。
      for (final l in yrcLines) {
        final text = l.text.trim();
        if (text.isEmpty) continue;
        lines.add(LyricLine(
          time: l.time,
          text: text,
          trans: _nearestTrans(transLines, l.time),
          chars: l.words,
        ));
      }
    } else {
      for (final l in _parseRaw(raw)) {
        final text = l.$2.trim();
        if (text.isEmpty) continue;
        lines.add(LyricLine(
          time: l.$1,
          text: text,
          trans: _nearestTrans(transLines, l.$1),
        ));
      }
    }

    lines.sort((a, b) => a.time.compareTo(b.time));
    return ParsedLyric(lines);
  }

  /// 主歌词可能是标准 LRC，也可能是 v1 端点的 JSON 行格式。
  static List<(double, String)> _parseRaw(String raw) {
    final trimmed = raw.trimLeft();
    if (trimmed.startsWith('{')) return _parseLrcJson(raw);
    return _parseLrc(raw);
  }

  /// 普通 LRC：一行可含多个时间戳；正文去掉所有时间标签。
  static List<(double, String)> _parseLrc(String lrc) {
    final out = <(double, String)>[];
    for (final line in lrc.split('\n')) {
      final matches = _timeReg.allMatches(line).toList();
      if (matches.isEmpty) continue;
      final text = line.replaceAll(_timeReg, '').trim();
      for (final m in matches) {
        out.add((
          _toSeconds(m.group(1)!, m.group(2)!, m.group(3)),
          text,
        ));
      }
    }
    return out;
  }

  /// v1 端点 JSON 行：`{"t":16240,"c":[{"tx":"..."}]}`。
  static List<(double, String)> _parseLrcJson(String jsonLines) {
    final out = <(double, String)>[];
    for (final line in jsonLines.split('\n')) {
      final s = line.trim();
      if (s.isEmpty || !s.startsWith('{')) continue;
      try {
        final j = jsonDecode(s);
        if (j is! Map) continue;
        final t = (j['t'] as num?)?.toInt() ?? 0;
        final content = (j['c'] as List?) ?? const [];
        final buf = StringBuffer();
        for (final c in content) {
          if (c is! Map) continue;
          buf.write(c['tx'] as String? ?? '');
        }
        final text = buf.toString().trim();
        if (text.isEmpty) continue;
        // 开头几秒的制作信息（作词/作曲/编曲/制作人…）不展示。
        if (t < 5000 && _creditReg.hasMatch(text)) continue;
        out.add((t / 1000, text));
      } catch (_) {
        // 单行损坏不影响其他歌词。
      }
    }
    return out;
  }

  static final _creditReg = RegExp(
    r'^(?:作词|作曲|编曲|制作人|制作|监制|出品|发行|录音师|录音|混音师|混音|母带工程师|母带|吉他|贝斯|鼓|键盘|弦乐|和声|人声|词|曲|OP|SP)\s*[:：]',
    caseSensitive: false,
  );

  /// 解析 v1 逐词格式：返回 (行起始ms, 逐词列表)。
  static List<({double time, String text, List<CharTime> words})> _parseYrc(
      String yrc) {
    final result = <({double time, String text, List<CharTime> words})>[];
    for (final line in yrc.split('\n')) {
      final m = _yrcLineReg.firstMatch(line.trim());
      if (m == null) continue;
      final words = <CharTime>[];
      for (final w in _yrcWordReg.allMatches(m.group(3)!)) {
        final startMs = int.parse(w.group(1)!);
        final text = w.group(3);
        if (text != null && text.isNotEmpty) {
          words.add(CharTime(text, startMs / 1000));
        }
      }
      if (words.isEmpty) continue;
      result.add((
        time: int.parse(m.group(1)!) / 1000,
        text: words.map((w) => w.ch).join(),
        words: words,
      ));
    }
    return result;
  }

  static double _toSeconds(String min, String sec, String? fracStr) {
    final frac = fracStr == null || fracStr.isEmpty
        ? 0.0
        : int.parse(fracStr.padRight(3, '0').substring(0, 3)) / 1000;
    return int.parse(min) * 60 + int.parse(sec) + frac;
  }

  static String? _nearestTrans(List<(double, String)> trans, double t) {
    String? best;
    var bestDelta = 1.5;
    for (final (time, text) in trans) {
      final d = (time - t).abs();
      if (d < bestDelta) {
        bestDelta = d;
        best = text.trim();
      }
    }
    return (best == null || best.isEmpty) ? null : best;
  }
}
