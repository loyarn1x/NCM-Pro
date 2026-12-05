import 'package:flutter_test/flutter_test.dart';
import 'package:ncm_pro/core/audio/lyrics.dart';

void main() {
  group('标准 LRC', () {
    test('多时间戳、毫秒与冒号小数位', () {
      final p = LyricParser.parse(
        raw: '''
[00:12.34]Hello
[00:20.5][00:40.500]World
[01:02:34]End
[ar:Artist]
[offset:500]
''',
      );
      expect(p.lines.map((e) => e.text).toList(), [
        'Hello',
        'World',
        'World',
        'End',
      ]);
      expect(p.lines[0].time, closeTo(12.34, 1e-9));
      expect(p.lines[1].time, closeTo(20.5, 1e-9));
      expect(p.lines[2].time, closeTo(40.5, 1e-9));
      expect(p.lines[3].time, closeTo(62.34, 1e-9));
    });

    test('翻译按最近时间匹配，超出阈值不匹配', () {
      final p = LyricParser.parse(
        raw: '[00:10.00]Hello\n[00:20.00]World',
        trans: '[00:10.10]你好\n[00:25.00]世界',
      );
      expect(p.lines[0].trans, '你好');
      expect(p.lines[1].trans, isNull);
    });

    test('currentIndexAt 处理边界与空歌词', () {
      final p = LyricParser.parse(raw: '[00:10.00]A\n[00:20.00]B\n[00:30.00]C');
      expect(p.currentIndexAt(9.99), -1);
      expect(p.currentIndexAt(10.0), 0);
      expect(p.currentIndexAt(19.99), 0);
      expect(p.currentIndexAt(20.0), 1);
      expect(p.currentIndexAt(100), 2);
      expect(ParsedLyric(const []).currentIndexAt(1), -1);
    });
  });

  group('JSON 行歌词（v1）', () {
    test('过滤开头制作信息，保留正常歌词', () {
      final p = LyricParser.parse(
        raw: '''
{"t":0,"c":[{"tx":"作词: "},{"tx":"某人","li":"x","or":"y"}]}
{"t":1000,"c":[{"tx":"作曲: "},{"tx":"某人"}]}
{"t":3000,"c":[{"tx":"La la la"}]}
{"t":5000,"c":[{"tx":"第一句"}]}
''',
      );
      expect(p.lines.map((e) => e.text).toList(), ['La la la', '第一句']);
      expect(p.lines[0].time, closeTo(3.0, 1e-9));
    });

    test('损坏行被跳过', () {
      final p = LyricParser.parse(
        raw: '''
{"t":1000,"c":[{"tx":"正常"}]}
{broken json
''',
      );
      expect(p.lines.single.text, '正常');
    });

    test('JSON 制作信息与标准 LRC 混合时两种格式都解析', () {
      final p = LyricParser.parse(
        raw: '''
{"t":0,"c":[{"tx":"作词: "},{"tx":"黄伟文"}]}
{"t":750,"c":[{"tx":"作曲: "},{"tx":"Vincent Chow"}]}
[00:03.000]监制 : Alvin Leong 梁荣骏
[00:15.982]差不多冬至一早一晚还是有雨
[00:19.952]当初的坚持现已令你很怀疑
''',
      );
      expect(p.lines.map((e) => e.text).toList(), [
        '差不多冬至一早一晚还是有雨',
        '当初的坚持现已令你很怀疑',
      ]);
      expect(p.lines.first.time, closeTo(15.982, 1e-9));
    });

    test('YRC 只覆盖部分行时用普通 LRC 补齐', () {
      final p = LyricParser.parse(
        raw: '[00:16.24]整句后备歌词\n[00:20.00]第二句后备歌词',
        yrc: '[16240,3600](16240,270,0)We (16510,210,0)were',
      );
      expect(p.lines.length, 2);
      expect(p.lines[0].chars, isNotNull);
      expect(p.lines[1].text, '第二句后备歌词');
    });
  });

  group('YRC 逐词', () {
    test('逐词时间、行文本与翻译', () {
      final p = LyricParser.parse(
        raw: '[00:16.24]整句后备歌词',
        trans: '[00:16.24]我们',
        yrc:
            '[16240,3600](16240,270,0)We (16510,210,0)were '
            '(16720,570,0)both',
      );
      expect(p.lines.length, 1);
      final line = p.lines.single;
      expect(line.time, closeTo(16.24, 1e-9));
      expect(line.text, 'We were both');
      expect(line.trans, '我们');
      expect(line.chars, isNotNull);
      expect(line.chars!.map((e) => e.ch).toList(), ['We ', 'were ', 'both']);
      expect(line.chars![0].time, closeTo(16.24, 1e-9));
      expect(line.chars![1].time, closeTo(16.51, 1e-9));
    });

    test('无逐词数据时回退整句 LRC', () {
      final p = LyricParser.parse(raw: '[00:05.00]Fallback');
      expect(p.lines.single.text, 'Fallback');
      expect(p.lines.single.chars, isNull);
    });
  });

  test('空输入返回空歌词', () {
    final p = LyricParser.parse(raw: '', trans: '', yrc: '');
    expect(p.isEmpty, isTrue);
    expect(p.lines, isEmpty);
  });
}
