import 'package:material_ui/material_ui.dart';

import 'breakpoints.dart';
import '../widgets/frost.dart';

/// 自适应主脚手架：
/// - compact：底部导航栏
/// - medium+：左侧 NavigationRail
/// Tab 切换带淡入+轻微滑动过渡（200ms，进出对称）。
class AdaptiveScaffold extends StatefulWidget {
  const AdaptiveScaffold({super.key, required this.pages, required this.destinations});

  final List<Widget> pages;
  final List<AdaptiveDestination> destinations;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold> {
  int _index = 0;
  final Set<int> _visited = {0};

  void _select(int i) {
    if (i == _index) return;
    setState(() {
      _index = i;
      _visited.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = windowSizeOf(context);
    final wide = size != WindowSize.compact;

    // IndexedStack 保留各 Tab 状态与滚动位置；首次访问时才构建页面。
    final body = Stack(
      children: [
        for (var i = 0; i < widget.pages.length; i++)
          if (_visited.contains(i))
            Offstage(
              offstage: i != _index,
              child: TickerMode(
                enabled: i == _index,
                child: widget.pages[i],
              ),
            ),
      ],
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
              child: Icon(Icons.music_note,
                  color: Theme.of(context).colorScheme.primary),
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
