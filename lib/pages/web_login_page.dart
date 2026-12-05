import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../app_services.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';

/// App 内网页登录：打开网易云登录页，登录成功后自动截取 MUSIC_U。
/// HttpOnly Cookie 无法用 document.cookie 读取，
/// Android 走原生 CookieManager 通道；其他平台回退 Token 登录。
class WebLoginPage extends StatefulWidget {
  const WebLoginPage({super.key});

  @override
  State<WebLoginPage> createState() => _WebLoginPageState();
}

class _WebLoginPageState extends State<WebLoginPage> {
  static const _cookieChannel = MethodChannel('ncm_pro/cookies');
  static const _loginUrl = 'https://music.163.com/#/login/';

  WebViewController? _controller;
  bool _loading = true;
  bool _done = false;
  String? _pageError;
  String? _loginError;

  @override
  void initState() {
    super.initState();
    _pollCookie();
  }

  /// 每 2 秒读一次原生 Cookie，出现 MUSIC_U 即登录成功。
  Future<void> _pollCookie() async {
    while (mounted && !_done) {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted || _done) return;
      String? musicU;
      String? rawCookie;
      // 1. 原生 CookieManager（能读 HttpOnly，Android 专用）
      if (Platform.isAndroid) {
        try {
          rawCookie = await _cookieChannel.invokeMethod<String>(
              'getCookie', {'url': 'https://music.163.com'});
          musicU = _extractMusicU(rawCookie);
        } catch (_) {}
      }
      // 2. JS 兜底（非 HttpOnly 时可读）
      if (musicU == null) {
        try {
          final controller = _controller;
          if (controller != null) {
            final js = await controller
                .runJavaScriptReturningResult('document.cookie');
            rawCookie = js.toString();
            musicU = _extractMusicU(rawCookie);
          }
        } catch (_) {}
      }
      if (musicU != null && musicU.isNotEmpty) {
        _done = true;
        try {
          // 传完整 Cookie 而不是单个 MUSIC_U：保留 __csrf，收藏/歌单写操作才可用。
          final cookie = rawCookie != null && rawCookie.contains('MUSIC_U=')
              ? rawCookie
              : musicU;
          await AppServices.instance.auth.loginWithToken(cookie);
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        } catch (e) {
          _done = false;
          if (mounted) setState(() => _loginError = e.toString());
        }
        return;
      }
    }
  }

  static String? _extractMusicU(String? cookie) {
    if (cookie == null || !cookie.contains('MUSIC_U=')) return null;
    // 排除引号：JS 返回值可能被引号包裹
    final match = RegExp(r'MUSIC_U=([^;"\\ "]+)').firstMatch(cookie);
    return match?.group(1);
  }

  @override
  void dispose() {
    _done = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Windows 无官方 WebView 插件：引导使用 Token 登录。
    if (Platform.isWindows) {
      return Scaffold(
        appBar: AppBar(title: const Text('网页登录')),
        body: EmptyState(
          icon: Icons.desktop_windows_outlined,
          text: 'Windows 端暂不支持内嵌网页登录\n请在登录页切换为「Token 登录」',
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('网页登录'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '重新加载',
            onPressed: () {
              setState(() {
                _pageError = null;
                _loading = true;
              });
              _controller?.loadRequest(Uri.parse(_loginUrl));
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller ?? _createController()),
          if (_loading && _pageError == null)
            const Center(child: CircularProgressIndicator()),
          if (_pageError != null)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.wifi_off_outlined, size: 56, color: cs.outline),
                  const SizedBox(height: Spacing.s16),
                  Text('页面加载失败',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: Spacing.s8),
                  Text(_pageError!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: Spacing.s16),
                  FilledButton(onPressed: _reload, child: const Text('重试')),
                ],
              ),
            ),
          if (_loginError != null)
            Positioned(
              left: Spacing.s16,
              right: Spacing.s16,
              bottom: Spacing.s16,
              child: Card(
                color: cs.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.s12),
                  child: Text(
                    '登录信息提取失败：$_loginError',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: cs.onErrorContainer),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _reload() {
    setState(() {
      _pageError = null;
      _loading = true;
    });
    _controller?.loadRequest(Uri.parse(_loginUrl));
  }

  WebViewController _createController() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Theme.of(context).colorScheme.surface)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) {
            setState(() {
              _loading = false;
            });
          }
        },
        onWebResourceError: (e) {
          // 主页面加载失败才提示（子资源失败忽略）。
          if (e.isForMainFrame == true && mounted) {
            setState(() {
              _pageError = e.description;
              _loading = false;
            });
          }
        },
      ));
    controller.loadRequest(Uri.parse(_loginUrl));
    _controller = controller;
    return controller;
  }
}
