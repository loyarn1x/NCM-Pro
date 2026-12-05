import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// 统一磨砂基底：模糊 + 半透明着色，低端机自动降级模糊强度。
class Frost extends StatelessWidget {
  const Frost({
    super.key,
    required this.child,
    this.sigma = 30,
    this.tintColor,
    this.opacity = 0.72,
    this.radius = AppRadius.md,
  });

  final Widget child;
  final double sigma;
  final Color? tintColor;
  final double opacity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final lowEnd = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final base = tintColor ?? Theme.of(context).colorScheme.surfaceContainer;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: lowEnd ? sigma / 2 : sigma,
          sigmaY: lowEnd ? sigma / 2 : sigma,
        ),
        child: ColoredBox(
          color: base.withValues(alpha: opacity),
          child: child,
        ),
      ),
    );
  }
}
