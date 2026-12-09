/// 数据模型（API JSON → 模型）。
library;

/// 网易接口返回的图片地址常为 http://，统一升级 https。
String httpsUrl(String url) =>
    url.startsWith('http://') ? 'https://${url.substring(7)}' : url;

class Song {
  Song({
    required this.id,
    required this.name,
    required this.artists,
    this.artistIds = const [],
    this.artistPicUrls = const [],
    this.album = '',
    this.picUrl = '',
    this.duration = 0,
    this.level = '',
    this.playUrl,
  });

  final int id;
  final String name;
  final List<String> artists;
  /// 与 [artists] 一一对应的歌手 ID（歌手头像接口用）。
  final List<int> artistIds;
  /// 与 [artists] 一一对应的歌手头像 URL（可能为空）。
  final List<String> artistPicUrls;
  final String album;
  final String picUrl;
  final int duration; // ms
  /// 音频质量标签：standard / higher / exhigh / lossless / hires。
  final String level;
  /// 本地文件 / 云盘直链（非 null 时绕过 song/url 请求）。
  final String? playUrl;

  String get artistText => artists.join(' / ');
  String get firstArtistPic => artistPicUrls.isNotEmpty ? artistPicUrls.first : '';
  int? get firstArtistId =>
      artistIds.isNotEmpty ? artistIds.first : null;

  Song copyWith({String? picUrl, String? level}) => Song(
        id: id,
        name: name,
        artists: artists,
        artistIds: artistIds,
        artistPicUrls: artistPicUrls,
        album: album,
        picUrl: picUrl ?? this.picUrl,
        duration: duration,
        level: level ?? this.level,
        playUrl: playUrl,
      );

  factory Song.fromApi(Map<String, dynamic> j) {
    // 兼容两种字段：新接口 al/ar，老接口 album/artists。
    final al = ((j['al'] as Map?) ?? (j['album'] as Map?) ?? {});
    final arList = ((j['ar'] as List?) ?? (j['artists'] as List?) ?? []);
    return Song(
      id: (j['id'] as num?)?.toInt() ?? 0,
      name: (j['name'] as String?) ?? '',
      artists: arList
          .map((e) => (e as Map)['name'] as String? ?? '')
          .where((n) => n.isNotEmpty)
          .toList(),
      artistIds: arList
          .map((e) => ((e as Map)['id'] as num?)?.toInt() ?? 0)
          .where((i) => i > 0)
          .toList(),
      artistPicUrls: arList
          .map((e) => httpsUrl(
                (e as Map)['picUrl'] as String? ??
                    (e['img1v1Url'] as String? ?? ''),
              ))
          .toList(),
      album: al['name'] as String? ?? '',
      picUrl: httpsUrl(
          (al['picUrl'] as String?) ?? (al['picStr'] as String?) ?? ''),
      duration: (j['dt'] as num?)?.toInt() ??
          (j['duration'] as num?)?.toInt() ??
          0,
      level: j['level'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'artists': artists,
        'artistIds': artistIds,
        'artistPicUrls': artistPicUrls,
        'album': album,
        'picUrl': picUrl,
        'duration': duration,
        'level': level,
      };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: j['name'] as String? ?? '',
        artists: ((j['artists'] as List?) ?? [])
            .map((e) => e?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList(),
        artistIds: ((j['artistIds'] as List?) ?? [])
            .map((e) => (e as num?)?.toInt() ?? 0)
            .where((i) => i > 0)
            .toList(),
        artistPicUrls: ((j['artistPicUrls'] as List?) ?? [])
            .map((e) => httpsUrl(e?.toString() ?? ''))
            .toList(),
        album: j['album'] as String? ?? '',
        picUrl: httpsUrl(j['picUrl'] as String? ?? ''),
        duration: (j['duration'] as num?)?.toInt() ?? 0,
        level: j['level'] as String? ?? '',
        playUrl: j['playUrl'] as String?,
      );
}

class Playlist {
  Playlist({
    required this.id,
    required this.name,
    this.picUrl = '',
    this.author = '',
    this.trackCount = 0,
    this.desc = '',
    this.specialType = 0,
  });

  final int id;
  final String name;
  final String picUrl;
  final String author;
  final int trackCount;
  final String desc;

  /// 5 = 我喜欢的音乐（网易云特殊歌单）。
  final int specialType;

  factory Playlist.fromApi(Map<String, dynamic> j) {
    final pic = httpsUrl(j['coverImgUrl'] as String? ??
        j['picUrl'] as String? ??
        '');
    return Playlist(
      id: (j['id'] as num?)?.toInt() ?? 0,
      name: j['name'] as String? ?? '',
      picUrl: pic,
      author: (j['creator'] as Map?)?['name'] as String? ??
          (j['user'] as Map?)?['nickname'] as String? ??
          '',
      trackCount: (j['trackCount'] as num?)?.toInt() ??
          (j['trackNumber'] as num?)?.toInt() ??
          0,
      desc: j['description'] as String? ?? j['copywriter'] as String? ?? '',
      specialType: (j['specialType'] as num?)?.toInt() ?? 0,
    );
  }

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: j['name'] as String? ?? '',
        picUrl: httpsUrl(j['picUrl'] as String? ?? ''),
        author: j['author'] as String? ?? '',
        trackCount: (j['trackCount'] as num?)?.toInt() ?? 0,
        desc: j['desc'] as String? ?? '',
        specialType: (j['specialType'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'picUrl': picUrl,
        'author': author,
        'trackCount': trackCount,
        'desc': desc,
        'specialType': specialType,
      };
}

class RadioProgram {
  RadioProgram({
    required this.id,
    required this.name,
    required this.songId,
    this.picUrl = '',
    this.artist = '',
    this.duration = 0,
    this.publishTime = '',
    this.playCount = 0,
  });

  final int id;
  final String name;
  /// mainSong 歌曲 ID（播放用）。
  final int songId;
  final String picUrl;
  final String artist;
  final int duration;
  final String publishTime;
  final int playCount;

  factory RadioProgram.fromApi(Map<String, dynamic> j) {
    final ms = (j['mainSong'] as Map?) ?? {};
    final song = Song.fromApi(Map<String, dynamic>.from(ms));
    final title = j['mainTitle'] as String?;
    return RadioProgram(
      id: (j['id'] as num?)?.toInt() ?? 0,
      name: (title == null || title.isEmpty) ? song.name : title,
      songId: song.id,
      picUrl: song.picUrl,
      artist: song.artistText,
      duration: (j['duration'] as num?)?.toInt() ?? 0,
      publishTime: (j['publishTime'] as num?)?.toInt().toString() ?? '',
      playCount: (j['playCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class RadioShow {
  RadioShow({
    required this.id,
    required this.name,
    this.picUrl = '',
    this.desc = '',
  });

  final int id;
  final String name;
  final String picUrl;
  final String desc;

  factory RadioShow.fromApi(Map<String, dynamic> j) => RadioShow(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: j['name'] as String? ?? '',
        picUrl: httpsUrl(
            j['coverUrl'] as String? ?? (j['picUrl'] as String? ?? '')),
        desc: j['brief'] as String? ?? (j['description'] as String? ?? ''),
      );
}

class CloudFile {
  CloudFile({
    required this.id,
    required this.name,
    required this.url,
    this.songId = 0,
    this.size = 0,
    this.duration = 0,
  });

  /// 云盘文件 ID（部分接口里与歌曲 ID 不同）。
  final int id;
  final String name;
  final String url;

  /// 可用于 song/url 的歌曲 ID。
  final int songId;
  final int size;
  final int duration;

  factory CloudFile.fromApi(Map<String, dynamic> j) {
    final simple = (j['simpleSong'] as Map?) ?? {};
    final songId = (j['songId'] as num?)?.toInt() ??
        (simple['id'] as num?)?.toInt() ??
        (j['id'] as num?)?.toInt() ??
        0;
    final name = (j['fileName'] as String?) ??
        (j['name'] as String?) ??
        (simple['name'] as String?) ??
        '';
    return CloudFile(
      id: (j['id'] as num?)?.toInt() ?? songId,
      name: name,
      url: httpsUrl((j['url'] as String?) ?? (j['mp3Url'] as String?) ?? ''),
      songId: songId,
      size: (j['fileSize'] as num?)?.toInt() ??
          (j['size'] as num?)?.toInt() ??
          0,
      duration: (j['duration'] as num?)?.toInt() ??
          (simple['duration'] as num?)?.toInt() ??
          0,
    );
  }
}

class MusicComment {
  MusicComment({
    required this.content,
    required this.nickname,
    this.avatarUrl = '',
    this.likeCount = 0,
    this.time = 0,
    this.replyCount = 0,
  });

  final String content;
  final String nickname;
  final String avatarUrl;
  final int likeCount;
  final int time; // unix seconds
  final int replyCount;

  factory MusicComment.fromApi(Map<String, dynamic> j) {
    final user = (j['user'] as Map?) ?? {};
    return MusicComment(
      content: j['content'] as String? ?? '',
      nickname: user['nickname'] as String? ?? '',
      avatarUrl: user['avatarUrl'] as String? ?? '',
      likeCount: (j['likedCount'] as num?)?.toInt() ?? 0,
      time: (j['time'] as num?)?.toInt() ?? 0,
      replyCount: (j['replyCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class UserInfo {
  UserInfo({required this.uid, required this.nickname, this.avatarUrl = ''});

  final int uid;
  final String nickname;
  final String avatarUrl;
}

/// 播放模式。
enum PlayMode { sequence, repeatOne, random }
