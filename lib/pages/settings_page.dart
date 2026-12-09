import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app_services.dart';
import '../ui/motion/app_page_route.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import 'login_page.dart';

/// 设置页：账号 / 音质 / 主题 / 缓存 / 关于。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final auth = context.auth;
    final settings = context.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        // 底部留出迷你播放条的高度，避免最后一张卡片被遮挡。
        padding: const EdgeInsets.fromLTRB(
          Spacing.s16,
          Spacing.s16,
          Spacing.s16,
          96,
        ),
        children: [
          // 账号
          AnimatedBuilder(
            animation: auth,
            builder: (context, _) => Card(
              child: ListTile(
                leading:
                    auth.isLoggedIn && (auth.avatarUrl?.isNotEmpty ?? false)
                    ? CoverImage(
                        url: auth.avatarUrl!,
                        size: 48,
                        radius: 24,
                        placeholderIcon: Icons.person,
                      )
                    : CircleAvatar(
                        child: Icon(
                          Icons.person,
                          color: cs.onSurfaceVariant,
                          size: 22,
                        ),
                      ),
                title: Text(
                  auth.isLoggedIn ? (auth.nickname ?? '网易云用户') : '未登录',
                ),
                subtitle: Text(
                  auth.isLoggedIn ? 'UID ${auth.uid}' : '登录后可使用收藏/每日推荐/云盘',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                trailing: auth.isLoggedIn
                    ? TextButton(
                        onPressed: () => _confirmLogout(context),
                        child: const Text('退出'),
                      )
                    : FilledButton(
                        onPressed: () => Navigator.of(
                          context,
                        ).push(AppPageRoute(builder: (_) => const LoginPage())),
                        child: const Text('登录'),
                      ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.s16),

          // 音质
          AnimatedBuilder(
            animation: settings,
            builder: (context, _) => Card(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.s16,
                      Spacing.s12,
                      Spacing.s16,
                      0,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '音质偏好',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  RadioGroup<int>(
                    groupValue: settings.quality,
                    onChanged: (v) {
                      if (v != null) settings.setQuality(v);
                    },
                    child: Column(
                      children: [
                        for (final (value, title, subtitle) in const [
                          (128000, '标准', '128kbps · AAC'),
                          (192000, '较高', '192kbps · AAC'),
                          (320000, '极高', '320kbps · AAC'),
                          (999000, '无损', 'FLAC · 需要黑胶 VIP'),
                          (999001, 'Hi-Res', '最高解析度 · 需要黑胶 VIP'),
                        ])
                          RadioListTile<int>(
                            value: value,
                            title: Text(title),
                            subtitle: Text(
                              subtitle,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.s16),

          // 主题
          AnimatedBuilder(
            animation: settings,
            builder: (context, _) => Card(
              child: SwitchListTile(
                title: const Text('深色模式'),
                subtitle: Text(
                  settings.isDark ? '当前：深色' : '当前：浅色',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: settings.isDark,
                onChanged: (_) => settings.toggleBrightness(),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.s16),

          // 关于
          Card(
            child: ListTile(
              leading: Icon(Icons.info_outline, color: cs.primary),
              title: const Text('关于 NCM Pro'),
              subtitle: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snap) => Text(
                  snap.hasData
                      ? 'v${snap.data!.version} (${snap.data!.buildNumber}) · 第三方网易云音乐播放器'
                      : '第三方网易云音乐播放器',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定退出当前账号吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.auth.logout();
    }
  }
}
