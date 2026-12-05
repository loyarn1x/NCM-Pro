import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../ui/motion/app_page_route.dart';
import '../ui/motion/curves.dart';
import '../ui/tokens.dart';
import 'qr_login_page.dart';
import 'web_login_page.dart';

/// 登录入口：列出全部登录方式供选择。
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final methods = <(IconData, String, String, VoidCallback)>[
      (
        Icons.qr_code_2,
        '扫码登录',
        '使用网易云音乐 App 扫码，最安全便捷',
        () => _open(context, const QrLoginPage()),
      ),
      (
        Icons.phone_android,
        '手机号登录',
        '手机号 + 密码',
        () => _open(context, const PasswordLoginPage()),
      ),
      (
        Icons.token_outlined,
        'Token 登录',
        '粘贴网页版复制的 MUSIC_U',
        () => _open(context, const TokenLoginPage()),
      ),
      (
        Icons.web_outlined,
        '网页登录',
        '在 App 内打开网易云页面直接登录，自动提取登录信息',
        () => _open(context, const WebLoginPage()),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('登录')),
      body: ListView(
        padding: const EdgeInsets.all(Spacing.s16),
        children: [
          for (var i = 0; i < methods.length; i++)
            _StaggeredItem(
              index: i,
              child: Card(
                child: ListTile(
                  leading: Icon(methods[i].$1, color: cs.primary, size: 28),
                  title: Text(
                    methods[i].$2,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    methods[i].$3,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  trailing: Icon(
                    Icons.chevron_right,
                    color: cs.onSurfaceVariant,
                  ),
                  onTap: methods[i].$4,
                ),
              ),
            ),
          const SizedBox(height: Spacing.s24),
          Text(
            '登录后可使用每日推荐、收藏、云盘等功能',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(AppPageRoute(builder: (_) => page));
  }
}

/// Token 登录页。
class TokenLoginPage extends StatefulWidget {
  const TokenLoginPage({super.key});

  @override
  State<TokenLoginPage> createState() => _TokenLoginPageState();
}

class _TokenLoginPageState extends State<TokenLoginPage> {
  final _tokenCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _doTokenLogin() async {
    setState(() => _error = null);
    try {
      await context.auth.loginWithToken(_tokenCtrl.text);
      if (mounted) {
        // 登录成功直接回到主界面（设置/首页），不要停在登录方式列表。
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Token 登录')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.s32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '1. 在浏览器打开 music.163.com 并登录\n'
                '2. F12 → 应用/存储 → Cookies → 复制 MUSIC_U 的值\n'
                '3. 粘贴到下方（完整 Cookie 字符串也可以）',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant, height: 1.6),
              ),
              const SizedBox(height: Spacing.s16),
              TextField(
                controller: _tokenCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'MUSIC_U / Cookie',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Spacing.s16),
              AnimatedBuilder(
                animation: context.auth,
                builder: (context, _) {
                  final auth = context.auth;
                  return FilledButton(
                    onPressed: auth.loggingIn ? null : _doTokenLogin,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: auth.loggingIn
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: cs.onPrimary,
                            ),
                          )
                        : const Text('登 录'),
                  );
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: Spacing.s8),
                Text(_error!, style: TextStyle(color: cs.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 账号密码登录页。
class PasswordLoginPage extends StatefulWidget {
  const PasswordLoginPage({super.key});

  @override
  State<PasswordLoginPage> createState() => _PasswordLoginPageState();
}

class _PasswordLoginPageState extends State<PasswordLoginPage> {
  final _phoneCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _doPwdLogin() async {
    setState(() => _error = null);
    try {
      await context.auth.loginPhone(_phoneCtrl.text.trim(), _pwdCtrl.text);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.auth;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('账号密码登录')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.s32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: '手机号',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Spacing.s16),
              TextField(
                controller: _pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '密码',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Spacing.s24),
              AnimatedBuilder(
                animation: auth,
                builder: (context, _) => FilledButton(
                  onPressed: auth.loggingIn ? null : _doPwdLogin,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  child: auth.loggingIn
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: cs.onPrimary,
                          ),
                        )
                      : const Text('登 录'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: Spacing.s8),
                Text(_error!, style: TextStyle(color: cs.error)),
              ],
              const SizedBox(height: Spacing.s16),
              Text(
                '密码仅本地 MD5 加密传输，不会明文保存',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.outline),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 入场淡入。
class _StaggeredItem extends StatefulWidget {
  const _StaggeredItem({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: MotionDur.normal,
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(MotionDur.staggerStep * widget.index, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = CurvedAnimation(
          parent: _c,
          curve: MotionCurve.standard,
        ).value;
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 16),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: Spacing.s12),
        child: widget.child,
      ),
    );
  }
}
