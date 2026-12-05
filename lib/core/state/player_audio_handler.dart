import 'package:audio_service/audio_service.dart';

import '../net/models.dart';
import 'player_controller.dart';

/// audio_service 桥接层：把系统媒体按钮（通知栏/锁屏/耳机）
/// 转发给 [PlayerController]，并把控制器状态同步到媒体会话。
///
/// 单独成类而不是让控制器直接继承 [BaseAudioHandler]，
/// 是因为基类已占用 `queue` 等成员名，与播放器队列语义冲突。
class PlayerAudioHandler extends BaseAudioHandler {
  PlayerAudioHandler(this._controller) {
    _controller.attachAudioHandler(this);
  }

  static const _artHeaders = {
    'User-Agent': 'Mozilla/5.0 (Linux; Android 12) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Referer': 'https://music.163.com/',
  };

  final PlayerController _controller;
  String? _lastMediaKey;

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seek(Duration position) => _controller.seekTo(position);

  @override
  Future<void> skipToNext() => _controller.next();

  @override
  Future<void> skipToPrevious() => _controller.prev();

  @override
  Future<void> stop() async {
    await _controller.clearQueue();
    await super.stop();
  }

  void publishState(PlaybackState state) => playbackState.add(state);

  void publishMediaItem(Song song, Duration duration) {
    final key = '${song.id}|${duration.inMilliseconds}|${song.picUrl}';
    if (key == _lastMediaKey) return;
    _lastMediaKey = key;
    mediaItem.add(
      MediaItem(
        id: '${song.id}',
        title: song.name,
        artist: song.artistText,
        album: song.album,
        duration: duration > Duration.zero ? duration : null,
        artUri: song.picUrl.isNotEmpty ? Uri.tryParse(song.picUrl) : null,
        artHeaders: _artHeaders,
      ),
    );
  }

  void publishQueue(List<Song> songs) {
    queue.add([
      for (final s in songs)
        MediaItem(
          id: '${s.id}',
          title: s.name,
          artist: s.artistText,
          album: s.album,
          duration: s.duration > 0 ? Duration(milliseconds: s.duration) : null,
          artUri: s.picUrl.isNotEmpty ? Uri.tryParse(s.picUrl) : null,
          artHeaders: _artHeaders,
        ),
    ]);
  }
}
