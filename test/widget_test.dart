import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ncm_pro/app_services.dart';
import 'package:ncm_pro/main.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppServices.instance.init();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(360, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ServiceScope(child: NcmProApp()));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> tapNav(WidgetTester tester, Type nav, String label) async {
    await tester.tap(
      find.descendant(of: find.byType(nav), matching: find.text(label)),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('全应用冒烟：服务装配 + 四个 Tab + 登录页不崩溃', (tester) async {
    await pumpApp(tester);

    // 底部导航四个 Tab 都在
    expect(find.text('首页'), findsWidgets);
    expect(find.text('音乐库'), findsWidgets);
    expect(find.text('发现'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
  });

  testWidgets('紧凑布局：逐个切换 Tab 不溢出', (tester) async {
    await pumpApp(tester);

    await tapNav(tester, NavigationBar, '音乐库');
    expect(find.text('我的歌单'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tapNav(tester, NavigationBar, '发现');
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('搜索歌曲 / 歌手 / 歌单 / 电台'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tapNav(tester, NavigationBar, '设置');
    expect(find.text('音质偏好'), findsOneWidget);
    expect(find.text('深色模式'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tapNav(tester, NavigationBar, '首页');
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽屏布局使用 NavigationRail，Tab 仍可切换', (tester) async {
    await pumpApp(tester, size: const Size(1000, 800));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tapNav(tester, NavigationRail, '发现');
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tapNav(tester, NavigationRail, '设置');
    expect(find.text('音质偏好'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置页：主题切换与音质选择生效', (tester) async {
    await pumpApp(tester);
    await tapNav(tester, NavigationBar, '设置');

    final settings = AppServices.instance.settings;
    expect(settings.isDark, isTrue);
    expect(settings.quality, 320000);

    await tester.tap(find.byType(Switch));
    await tester.pump(const Duration(milliseconds: 200));
    expect(settings.isDark, isFalse);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.light);

    await tester.ensureVisible(find.text('无损'));
    await tester.tap(find.text('无损'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(settings.quality, 999000);

    // 恢复默认，避免影响其他用例与后续运行。
    await tester.tap(find.text('极高'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(settings.quality, 320000);
    await tester.tap(find.byType(Switch));
    await tester.pump(const Duration(milliseconds: 200));
    expect(settings.isDark, isTrue);
  });

  testWidgets('本地歌单可创建、编辑信息并删除', (tester) async {
    await pumpApp(tester);
    await tapNav(tester, NavigationBar, '音乐库');

    // 创建：+ -> 本地歌单 -> 填名称/简介 -> 保存
    await tester.tap(find.byTooltip('新建歌单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地歌单'));
    await tester.pumpAndSettle();

    var fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), '测试歌单');
    await tester.enterText(fields.at(1), '测试简介');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('测试歌单'), findsOneWidget);
    expect(find.text('本地 · 0 首 · 测试简介'), findsOneWidget);

    // 编辑信息
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑信息'));
    await tester.pumpAndSettle();
    fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '新简介');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('本地 · 0 首 · 新简介'), findsOneWidget);

    // 删除
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除歌单'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('测试歌单'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('登录入口路由可打开并返回（ServiceScope 跨路由可达）', (tester) async {
    await pumpApp(tester);
    await tapNav(tester, NavigationBar, '设置');

    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.text('手机号登录'), findsOneWidget);
    expect(find.text('Token 登录'), findsOneWidget);
    expect(find.text('网页登录'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('音质偏好'), findsOneWidget);
  });
}
