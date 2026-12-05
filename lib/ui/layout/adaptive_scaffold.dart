import 'package:material_ui/material_ui.dart';

import '../motion/curves.dart';
import '../widgets/frost.dart';
import 'breakpoints.dart';

/// 自适应主脚手架：
/// - compact：底部导航栏
/// - medium+：左侧 NavigationRail
/// Tab 切换：新页淡入 + 轻推移，旧页淡出（同一条曲线，150ms）。
class AdaptiveScaffold extends StatefulWidget {
  const AdaptiveScaffold({
    super.key,
    required this.pages,
    required this.destinations,
  });

  final List<Widget> pages;
  final List<AdaptiveDestination> destinations;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  int? _previous;
  int _direction = 1;

  late final AnimationController _transition =
      AnimationController(vsync: this, duration: MotionDur.normal, value: 1)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed &&
              mounted &&
              _previous != null) {
            setState(() => _previous = null);
          }
        });

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  void _select(int i) {
    if (i == _index) return;
    setState(() {
      _previous = _index;
      _direction = i > _index ? 1 : -1;
      _index = i;
    });
    _transition.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final size = windowSizeOf(context);
    final wide = size != WindowSize.compact;

    final body = AnimatedBuilder(
      animation: _transition,
      builder: (context, _) {
        final t = CurvedAnimation(
          parent: _transition,
          curve: MotionCurve.standard,
        ).value;

        // 每个页面使用固定层级包装（仅参数变化），配合 key 保证
        // 切换 Tab 时只移动位置、不重建页面状态。
        Widget slot(int i, {required bool current}) {
          final leaving = i == _previous;
          final active = current || leaving;
          final dx = current
              ? _direction * 0.04 * (1 - t)
              : -_direction * 0.02 * t;
          final opacity = current
              ? t
              : leaving
              ? (1 - t).clamp(0.0, 1.0)
              : 0.0;
          return KeyedSubtree(
            key: ValueKey('tab-$i'),
            child: Offstage(
              offstage: !active,
              child: TickerMode(
                enabled: active,
                child: IgnorePointer(
                  ignoring: !current,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(dx, 0),
                      child: widget.pages[i],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        // 先画离场页，再画当前页，保证新页始终在最上层。
        return Stack(
          children: [
            for (var i = 0; i < widget.pages.length; i++)
              if (i != _index) slot(i, current: false),
            slot(_index, current: true),
          ],
        );
      },
    );

    return Scaffold(
      body: wide ? _railBody(body) : body,
      bottomNavigationBar: wide
          ? null
          : Frost(
              radius: 0,
              child: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: _select,
                destinations: [
                  for (final d in widget.destinations)
                    NavigationDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.icon),
                      label: d.label,
                    ),
                ],
              ),
            ),
    );
  }

  Widget _railBody(Widget body) => Row(
    children: [
      NavigationRail(
        selectedIndex: _index,
        onDestinationSelected: _select,
        labelType: NavigationRailLabelType.all,
        leading: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Icon(
            Icons.music_note,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        destinations: [
          for (final d in widget.destinations)
            NavigationRailDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.icon),
              label: Text(d.label),
            ),
        ],
      ),
      const VerticalDivider(width: 1),
      Expanded(child: body),
    ],
  );
}

class AdaptiveDestination {
  const AdaptiveDestination({required this.icon, required this.label});

  final IconData icon;
  final String label;
}
