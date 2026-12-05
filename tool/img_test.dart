// ignore_for_file: avoid_print
// 用 dart:io HttpClient（cached_network_image 底层同款）直接拉图，
// 对比：无额外头 / 带浏览器 UA+Referer / 显式空 UA。
import 'dart:io';

const url =
    'https://p2.music.126.net/BujIBW6U7z9FOkSJWRdK1w==/109951174170850850.jpg';

Future<void> tryFetch(String label, Map<String, String> headers) async {
  try {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 10);
    final req = await client.getUrl(Uri.parse(url));
    headers.forEach((k, v) => req.headers.set(k, v));
    final resp = await req.close();
    final len = await resp.fold<int>(0, (a, b) => a + b.length);
    print('$label: status=${resp.statusCode} bytes=$len');
  } catch (e) {
    print('$label: 异常 $e');
  }
}

Future<void> main() async {
  // 1. 完全不加头（dart:io 默认行为，cached_network_image 默认即此）
  await tryFetch('1 默认(无自定义头)', {});
  // 2. 浏览器 UA + Referer
  await tryFetch(
      '2 浏览器UA+Referer',
      {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 12) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Referer': 'https://music.163.com/',
      });
  // 3. 显式覆盖 UA 为空
  await tryFetch('3 显式空UA', {'User-Agent': ''});
}
