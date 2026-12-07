import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../net/models.dart';
import '../net/netease_client.dart';
import '../storage/app_storage.dart';
import 'player_audio_handler.dart';
import 'settings_controller.dart';

/// 播放控制器：队列、播放模式、URL 解析（含本地文件/云盘直链）、
/// 进度流、播放历史。全应用唯一播放入口。
///
/// 系统媒体会话由 [PlayerAudioHandler] 桥接，状态经 [_audioSink]
/// 同步到 Android 通知栏 / 锁屏 / 耳机按键。
class PlayerController extends ChangeNotifier {
  PlayerController({
    required NeteaseClient client,
    required SettingsController settings,
    required AppStorage storage,
    // ignore: prefer_initializing_formals
  }) : _client = client,
       // ignore: prefer_initializing_formals
       _settings = settings,
       // ignore: prefer_initializing_formals
       _storage = storage {
    // 队列播完：单曲循环重播，否则自动下一首。
    _stateSub = _player.processingStateStream.listen((state) async {
      if (state != ProcessingState.completed || _advancing) return;
      _advancing = true;
      try {
        if (_mode == PlayMode.repeatOne) {
          await playAt(_index);
        } else {
          await next(auto: true);
        }
      } finally {
        _advancing = false;
      }
    });
    _positionSub = _player.positionStream.listen((p) {
      _position = p;
      notifyListeners();
    });
    _playerSub = _player.playerStateStream.listen((_) => _tick());
  }

  final NeteaseClient _client;
  final SettingsController _settings;
  final AppStorage _storage;
  final AudioPlayer _player = AudioPlayer();
  final _rng = Random();
  StreamSubscription<ProcessingState>? _stateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _playerSub;
  bool _advancing = false;

  List<Song> _queue = [];
  int _index = -1;
  String _queueSource = '';
  PlayMode _mode = PlayMode.sequence;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _loadError;
  bool _loading = false;
  int _skipCount = 0; // 连续跳过计数（防全队列无版权时无限循环）
  int _playToken = 0; // 快速切歌时丢弃过期的异步加载结果

  /// 内存缓存：songId -> url（同一首歌会话内不重复请求）。
  final Map<int, String> _urlCache = {};

  /// 当前账号收藏的歌曲 ID（用于播放页/菜单爱心高亮）。
  Set<int> _likedIds = {};
  bool _likedReady = false;

  /// 系统媒体会话桥（仅移动端注册，测试/桌面为空）。
  PlayerAudioHandler? _audioSink;

  List<Song> get queue => _queue;
  int get index => _index;

  /// 当前队列的来源名称（歌单名等），用于播放页展示。
  String get queueSource => _queueSource;
  PlayMode get mode => _mode;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
  String? get loadError => _loadError;
  bool get loading => _loading;
  Song? get current =>
      (_index >= 0 && _index < _queue.length) ? _queue[_index] : null;
  bool get hasQueue => _queue.isNotEmpty;
  bool get likedReady => _likedReady;

  /// 是否已收藏（未加载完成时默认未点亮）。
  bool isLiked(int songId) => _likedIds.contains(songId);

  Duration get remaining {
    final r = _duration - _position;
    return r.isNegative ? Duration.zero : r;
  }

  // ─── 播放队列 ───────────────────────────────────────────

  Future<void> init() async {
    await _player.setVolume(1.0);
    if (_client.isLoggedIn) unawaited(refreshLikedState());
  }

  /// 设置播放器音量（just_audio，0.0 ~ 1.0）。
  Future<void> setVolume(double v) async {
    final clamped = v.clamp(0.0, 1.0);
    await _player.setVolume(clamped);
  }

  /// 播放一个队列（source 名称仅用于 UI 展示来源）。
  Future<void> playQueue(List<Song> songs, {int start = 0, String source = ''}) async {
    _queueSource = source;
    _queue = List.of(songs);
    _skipCount = 0;
    _publishQueue();
    if (_queue.isEmpty) {
      _index = -1;
      _tick();
      return;
    }
    await playAt(start.clamp(0, _queue.length - 1));
  }

  Future<void> playAt(int i) async {
    if (i < 0 || i >= _queue.length) return;
    final token = ++_playToken;
    _index = i;
    final song = _queue[i];
    _loading = true;
    _loadError = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _isPlaying = false;
    _tick();

    try {
      final url = await _resolveUrl(song);
      if (token != _playToken) return;
      if (url == null) {
        _loadError = '《${song.name}》无版权或需要 VIP，已跳过';
        _loading = false;
        _tick();
        // 防止全队列无版权时无限跳过。
        _skipCount++;
        if (_skipCount < _queue.length) {
          await Future.delayed(const Duration(seconds: 1));
          if (token == _playToken && _index == i && _queue.isNotEmpty) {
            await next(auto: true);
          }
        }
        return;
      }
      _skipCount = 0;
      final source = song.playUrl != null && !song.playUrl!.startsWith('http')
          ? AudioSource.file(url)
          : AudioSource.uri(Uri.parse(url));
      await _player.setAudioSource(source);
      if (token != _playToken) return;
      // 关键：just_audio 的 play() Future 直到暂停/播放结束才完成，
      // 绝不能 await，否则 loading 永远不消失（播放按钮一直转圈）。
      _loading = false;
      _tick();
      unawaited(
        _player.play().catchError((Object e) {
          if (token == _playToken) {
            _loadError = '播放失败：$e';
            _loading = false;
            _tick();
          }
        }),
      );
      unawaited(_storage.pushHistory(song.toJson()));
    } catch (e) {
      if (token == _playToken) _loadError = '播放失败：$e';
    } finally {
      if (token == _playToken && _loading) {
        _loading = false;
        _tick();
      }
    }
  }

  Future<void> next({bool auto = false}) async {
    if (_queue.isEmpty) return;
    int i;
    switch (_mode) {
      case PlayMode.repeatOne:
        i = _index;
        break;
      case PlayMode.random:
        i = _queue.length == 1 ? 0 : _rng.nextInt(_queue.length);
        break;
      case PlayMode.sequence:
        i = (_index + 1) % _queue.length;
        if (auto && _index == -1) i = 0;
        break;
    }
    await playAt(i);
  }

  Future<void> prev() async {
    if (_queue.isEmpty) return;
    if (_position.inSeconds > 3 || _mode == PlayMode.repeatOne) {
      await _player.seek(Duration.zero);
      return;
    }
    final i = _mode == PlayMode.random
        ? _rng.nextInt(_queue.length)
        : (_index - 1 + _queue.length) % _queue.length;
    await playAt(i);
  }

  Future<void> togglePlay() async {
    if (current == null) return;
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seekTo(Duration d) async {
    await _player.seek(d);
    _position = d;
    _tick();
  }

  // ─── audio_service 系统控制回调 ────────────────────────

  /// 由 [PlayerAudioHandler] 构造时调用：立即回放一次当前状态。
  void attachAudioHandler(PlayerAudioHandler handler) {
    _audioSink = handler;
    _publishQueue();
    _publishPlaybackState();
    final song = current;
    if (song != null) _publishMediaItem(song);
  }

  Future<void> play() async {
    if (current == null) return;
    // 同 playAt：play() 要等播放结束才完成，不能阻塞按钮状态。
    unawaited(
      _player.play().catchError((Object e) {
        _loadError = '播放失败：$e';
        _tick();
      }),
    );
    _tick();
  }

  Future<void> pause() async {
    await _player.pause();
    _tick();
  }

  Future<void> seek(Duration position) => seekTo(position);

  Future<void> skipToNext() => next();

  Future<void> skipToPrevious() => prev();

  Future<void> stop() async {
    await clearQueue();
  }

  void setMode(PlayMode m) {
    _mode = m;
    _tick();
  }

  void nextMode() {
    _mode = switch (_mode) {
      PlayMode.sequence => PlayMode.repeatOne,
      PlayMode.repeatOne => PlayMode.random,
      PlayMode.random => PlayMode.sequence,
    };
    _tick();
  }

  /// 在队列头部插入并播放（单曲点击）。
  Future<void> playSongInsert(Song song) async {
    if (_queue.isNotEmpty) {
      _queue.insert(0, song);
      if (_index >= 0) _index++;
      _publishQueue();
      await playAt(0);
    } else {
      await playQueue([song]);
    }
  }

  /// 从队列移除一项，并正确维护当前索引/播放状态。
  Future<void> removeAt(int i) async {
    if (i < 0 || i >= _queue.length) return;
    final removedCurrent = i == _index;
    _queue.removeAt(i);
    _publishQueue();

    if (_queue.isEmpty) {
      _index = -1;
      _position = Duration.zero;
      _duration = Duration.zero;
      _isPlaying = false;
      await _player.stop();
      _tick();
      return;
    }

    if (removedCurrent) {
      final nextIndex = i % _queue.length;
      _index = nextIndex;
      await playAt(nextIndex);
      return;
    }

    if (i < _index) _index--;
    _tick();
  }

  /// 清空队列并停止播放。
  Future<void> clearQueue() async {
    _playToken++;
    _queue = [];
    _index = -1;
    _position = Duration.zero;
    _duration = Duration.zero;
    _isPlaying = false;
    _publishQueue();
    await _player.stop();
    _tick();
  }

  /// 拉取收藏 ID 集合（客户端有 30 秒缓存，重复调用成本低）。
  Future<void> refreshLikedState() async {
    if (!_client.isLoggedIn) {
      if (_likedIds.isNotEmpty || !_likedReady) {
        _likedIds = {};
        _likedReady = true;
        notifyListeners();
      }
      return;
    }
    try {
      final ids = await _client.likedSongIds();
      _likedIds = ids.toSet();
      _likedReady = true;
      notifyListeners();
    } catch (_) {
      // 收藏状态拉取失败不影响播放，保持上次结果。
    }
  }

  /// 是否正在播放这首歌（供列表高亮）。
  bool isPlayingSong(Song s) => current?.id == s.id;
  bool isPlayingLocalOrCloud(Song s) =>
      current?.id == s.id && current?.playUrl != null;

  /// 切换收藏（自动判断当前收藏状态，支持取消收藏）。
  Future<void> toggleLike(Song song) async {
    try {
      final liked = await _client.toggleLike(song.id);
      if (liked) {
        _likedIds.add(song.id);
      } else {
        _likedIds.remove(song.id);
      }
      _likedReady = true;
      _loadError = null;
      _tick();
    } catch (e) {
      _loadError = '收藏操作失败：$e';
      _tick();
    }
  }

  // ─── URL 解析 ───────────────────────────────────────────

  Future<String?> _resolveUrl(Song song) async {
    final direct = song.playUrl;
    if (direct != null && direct.isNotEmpty) return direct;
    final cached = _urlCache[song.id];
    if (cached != null) return cached;
    final url = await _client.songUrl(song.id, br: _settings.quality);
    if (url != null) {
      _urlCache[song.id] = url;
      return url;
    }
    // 未登录兜底：外链直出（免费歌曲有效；VIP/无版权会 404，由播放错误处理）。
    return 'https://music.163.com/song/media/outer/url?id=${song.id}.mp3';
  }

  // ─── 状态同步 / 系统媒体会话 ───────────────────────────

  void _tick() {
    _position = _player.position;
    final d = _player.duration;
    if (d != null) _duration = d;
    _isPlaying = _player.playing;
    _publishPlaybackState();
    final song = current;
    if (song != null) _publishMediaItem(song);
    notifyListeners();
  }

  void _publishPlaybackState() {
    final song = current;
    final processing = song == null
        ? AudioProcessingState.idle
        : _loading
        ? AudioProcessingState.loading
        : AudioProcessingState.ready;
    _audioSink?.publishState(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          _isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processing,
        playing: _isPlaying,
        updatePosition: _position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _index >= 0 ? _index : null,
      ),
    );
  }

  void _publishMediaItem(Song song) {
    final duration = _duration > Duration.zero
        ? _duration
        : song.duration > 0
        ? Duration(milliseconds: song.duration)
        : Duration.zero;
    _audioSink?.publishMediaItem(song, duration);
  }

  /// 把当前队列同步给系统，保证通知栏可显示上一首/下一首。
  void _publishQueue() {
    _audioSink?.publishQueue(_queue);
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _positionSub?.cancel();
    _playerSub?.cancel();
    _audioSink = null;
    _player.dispose();
    super.dispose();
  }
}
