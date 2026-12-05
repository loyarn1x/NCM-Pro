import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app_services.dart';
import '../ui/tokens.dart';

/// 扫码登录：展示网易云登录二维码，轮询扫码状态。
class QrLoginPage extends StatefulWidget {
  const QrLoginPage({super.key});

  @override
  State<QrLoginPage> createState() => _QrLoginPageState();
}

class _QrLoginPageState extends State<QrLoginPage> {
  bool _starting = true;
  String? _error;
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      await context.auth.startQrLogin();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _starting = false);
  }

  @override
  void dispose() {
    AppServices.instance.auth.cancelQrLogin();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('扫码登录')),
      body: AnimatedBuilder(
        animation: context.auth,
        builder: (context, _) {
          final auth = context.auth;
          if (auth.isLoggedIn && !_popped) {
            _popped = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            });
          }
          if (_starting) return const Center(child: CircularProgressIndicator());
          if (_error != null || auth.qrUrl.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.s24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.qr_code_2, size: 56, color: cs.outline),
                    const SizedBox(height: Spacing.s16),
                    Text(_error ?? '二维码获取失败，请重试',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: Spacing.s16),
                    FilledButton(onPressed: _start, child: const Text('重试')),
                  ],
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(Spacing.s24),
            child: Column(
              children: [
                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(Spacing.s16),
                    child: QrImageView(
                      data: auth.qrUrl,
                      version: QrVersions.auto,
                      size: 220,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Colors.black,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Spacing.s24),
                Text(
                  auth.qrStatus.isEmpty ? '请使用网易云音乐 App 扫码' : auth.qrStatus,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: Spacing.s8),
                Text(
                  '扫码后在手机上确认登录',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: Spacing.s24),
                TextButton.icon(
                  onPressed: _start,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('刷新二维码'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
