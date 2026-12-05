import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ncm_pro/app_services.dart';
import 'package:ncm_pro/core/net/models.dart';
import 'package:ncm_pro/core/net/netease_client.dart';
import 'package:ncm_pro/pages/search_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppServices.instance.init();
  });

  Future<void> pumpSearch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ServiceScope(
        child: MaterialApp(
          home: SearchPage(
            search: (kw) async {
              await Future<void>.delayed(const Duration(milliseconds: 20));
              return SearchResult(
                songs: [
                  Song(id: 1, name: '测试歌曲-$kw', artists: const ['测试歌手']),
                ],
                playlists: const [],
                artists: const [],
                radios: const [],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('输入关键词后点击搜索立即切换并显示结果', (tester) async {
    await AppServices.instance.storage.clearSearchHistory();
    await pumpSearch(tester);

    await tester.enterText(find.byType(TextField), '晴天');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pump();

    expect(find.text('搜索中…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('测试歌曲-晴天'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点击历史词后搜索立即生效', (tester) async {
    await AppServices.instance.storage.clearSearchHistory();
    await AppServices.instance.storage.pushSearchHistory('历史关键词');
    await pumpSearch(tester);

    expect(find.text('历史关键词'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '历史关键词'));
    await tester.pump();

    expect(find.text('搜索中…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('测试歌曲-历史关键词'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
