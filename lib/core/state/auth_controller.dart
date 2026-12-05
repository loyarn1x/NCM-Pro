import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../net/models.dart';
import '../net/netease_client.dart';
import '../storage/app_storage.dart';

/// 登录态：二维码 / 手机密码登录、登出、扫码轮询。
class AuthController extends ChangeNotifier {
  AuthController(this._storage, this._client);

  final AppStorage _storage;
  final NeteaseClient _client;

  int? _uid;
  String? _nickname;
  String? _avatarUrl;
  String _qrUrl = '';
  String _qrStatus = ''; // 扫码提示文案
  bool _loggingIn = false;

  int? get uid => _uid;
  String? get nickname => _nickname;
  String? get avatarUrl => _avatarUrl;
  String get qrUrl => _qrUrl;
  String get qrStatus => _qrStatus;
  bool get isLoggedIn => _uid != null && _uid! > 0;
  bool get loggingIn => _loggingIn;

  Timer? _qrTimer;
  int _qrN = 0;

  Future<void> load() async {
    _uid = _storage.uid;
    _nickname = _storage.nickname;
    _avatarUrl = _storage.avatarUrl;
    notifyListeners();
    // 老版本登录态可能只存了 uid/cookie，没有头像；启动后静默补全资料。
    if (!isLoggedIn) return;
    try {
      final info = await _client.accountInfo();
      if (info.uid <= 0) return;
      final nickname =
          info.nickname.isNotEmpty ? info.nickname : (_nickname ?? '');
      final avatar = info.avatarUrl.isNotEmpty
          ? httpsUrl(info.avatarUrl)
          : httpsUrl(_avatarUrl ?? '');
      if (info.uid != _uid ||
          nickname != _nickname ||
          avatar != _avatarUrl) {
        await _applyUser(info.uid, nickname, avatar);
      }
    } catch (_) {
      // 离线时保留本地缓存资料，不阻塞启动。
    }
  }

  /// 发起二维码登录（返回二维码图片 URL）。
  Future<void> startQrLogin() async {
    _qrTimer?.cancel();
    final ticket = await _client.loginQrCreate();
    _qrUrl = ticket.qrUrl.isNotEmpty
        ? ticket.qrUrl
        // 部分端点不返回 qrurl，按官方规则用 unikey 拼装。
        : 'https://music.163.com/login?codekey='
            '${Uri.encodeComponent(ticket.unikey)}';
    _qrStatus = '请使用网易云音乐 App 扫码';
    notifyListeners();
    _qrN = 0;
    _pollQr(ticket.unikey);
  }

  /// Token 登录：粘贴网页端复制的 MUSIC_U 值或完整 Cookie 字符串。
  Future<void> loginWithToken(String input) async {
    final raw = input.trim();
    if (raw.isEmpty) {
      throw NetEaseException(-1, '请先粘贴 Token');
    }
    _loggingIn = true;
    notifyListeners();
    try {
      final cookies = _parseCookieInput(raw);
      final musicU = cookies['MUSIC_U'];
      if (musicU == null || musicU.isEmpty) {
        throw NetEaseException(-1, '未找到 MUSIC_U，请确认复制的是网页版登录凭据');
      }
      // 网页登录的完整 Cookie 里含 __csrf，写操作（收藏/歌单）需要它；
      // 只粘贴 MUSIC_U 时本地生成一个，并同步写回 Cookie，避免写操作被拒。
      cookies.putIfAbsent('__csrf', _newCsrfToken);
      // 写入 cookie 并校验有效性。
      // 网络抖动重试一次（弱网常见）；仅服务端明确拒绝才判定 Token 无效。
      await _storage.saveCookies(cookies);
      NetEaseException? netErr;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final info = await _client.accountInfo();
          if (info.uid <= 0) {
            await _storage.clearUser();
            throw NetEaseException(0, 'Token 无效或已过期，请重新复制');
          }
          _uid = info.uid;
          _nickname = info.nickname;
          _avatarUrl = httpsUrl(info.avatarUrl);
          await _storage.saveUser(
              uid: info.uid,
              nickname: info.nickname,
              avatarUrl: _avatarUrl);
          notifyListeners();
          return;
        } on NetEaseException catch (e) {
          if (e.code == 0) {
            // 服务端明确拒绝：Token 无效，清掉刚存的 cookie 并报错。
            await _storage.clearUser();
            rethrow;
          }
          netErr = e;
          // ignore: avoid_print
          print('[auth] 校验网络失败(第${attempt + 1}次): $e');
        }
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 800));
        }
      }
      throw netErr ?? NetEaseException(-1, '登录校验失败，请重试');
    } finally {
      _loggingIn = false;
      notifyListeners();
    }
  }

  /// 支持纯 MUSIC_U 值、`MUSIC_U=xxx`、以及整段 `a=1; b=2` Cookie。
  Map<String, String> _parseCookieInput(String raw) {
    if (!raw.contains('=')) return {'MUSIC_U': raw};
    final out = <String, String>{};
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      final name = part.substring(0, i).trim();
      final value = part.substring(i + 1).trim();
      if (name.isEmpty || value.isEmpty) continue;
      out[name] = value;
    }
    return out;
  }

  /// 生成 32 位十六进制 CSRF Token（与网页端规则一致）。
  String _newCsrfToken() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void _pollQr(String unikey) {
    _qrTimer?.cancel();
    _qrTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      _qrN++;
      try {
        final r = await _client.loginQrCheck(unikey, _qrN);
        switch (r.code) {
          case 800:
            _qrTimer?.cancel();
            _qrStatus = '二维码已过期，请点击刷新';
            notifyListeners();
            break;
          case 801:
            if (_qrStatus != '等待扫码') {
              _qrStatus = '等待扫码';
              notifyListeners();
            }
            break;
          case 802:
            if (_qrStatus != '已扫码，请在手机上确认登录') {
              _qrStatus = '已扫码，请在手机上确认登录';
              notifyListeners();
            }
            break;
          case 803:
            _qrTimer?.cancel();
            final cookies = _storage.cookies;
            if (r.cookie.isNotEmpty) {
              for (final part in r.cookie.split(';')) {
                final i = part.indexOf('=');
                if (i > 0) {
                  cookies[part.substring(0, i).trim()] =
                      part.substring(i + 1).trim();
                }
              }
            }
            await _storage.saveCookies(cookies);
            var uid = r.uid;
            var nickname = r.nickname;
            var avatar = r.avatarUrl;
            if (uid <= 0) {
              // 部分版本 803 响应不带 profile，用 cookie 再取一次账号信息。
              try {
                final info = await _client.accountInfo();
                uid = info.uid;
                nickname = info.nickname;
                avatar = info.avatarUrl;
              } catch (_) {}
            }
            if (uid > 0) {
              await _applyUser(uid, nickname, avatar);
            } else {
              _qrStatus = '登录成功但获取账号信息失败，请重试';
              notifyListeners();
            }
            break;
          default:
            _qrTimer?.cancel();
            _qrStatus = r.message.isNotEmpty ? r.message : '登录失败，请重试';
            notifyListeners();
        }
      } catch (_) {
        // 轮询瞬时失败忽略。
      }
    });
  }

  Future<void> loginPhone(String username, String password) async {
    if (username.trim().isEmpty || password.isEmpty) {
      throw NetEaseException(-1, '请输入手机号与密码');
    }
    _loggingIn = true;
    notifyListeners();
    try {
      final pwdMd5 = md5.convert(utf8.encode(password)).toString();
      final r = await _client.loginPhone(username, pwdMd5);
      if (r.code == 520 || r.code == 200) {
        await _applyUser(r.uid, r.nickname, r.avatarUrl);
      } else {
        throw NetEaseException(r.code, r.message.isNotEmpty ? r.message : '登录失败');
      }
    } finally {
      _loggingIn = false;
      notifyListeners();
    }
  }

  Future<void> _applyUser(int uid, String nickname, String avatarUrl) async {
    _uid = uid;
    _nickname = nickname;
    _avatarUrl = httpsUrl(avatarUrl);
    await _storage.saveUser(
        uid: uid, nickname: nickname, avatarUrl: _avatarUrl);
    _qrTimer?.cancel();
    _qrStatus = '';
    notifyListeners();
  }

  Future<void> logout() async {
    _qrTimer?.cancel();
    _qrUrl = '';
    _qrStatus = '';
    _uid = null;
    _nickname = null;
    _avatarUrl = null;
    await _storage.clearUser();
    notifyListeners();
  }

  /// 离开扫码页时停止轮询，避免后台空转。
  void cancelQrLogin() {
    _qrTimer?.cancel();
    _qrTimer = null;
    _qrStatus = '';
  }

  @override
  void dispose() {
    _qrTimer?.cancel();
    super.dispose();
  }
}
