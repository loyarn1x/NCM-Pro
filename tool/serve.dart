// 极简静态文件服务器：dart run tool/serve.dart [port] [dir]
import 'dart:io';

Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? int.parse(args[0]) : 8321;
  final dir = args.length > 1 ? args[1] : 'build/web';
  final root = Directory(dir).absolute.path;
  const types = {
    'html': 'text/html; charset=utf-8',
    'js': 'application/javascript; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'json': 'application/json; charset=utf-8',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'svg': 'image/svg+xml',
    'ttf': 'font/ttf',
    'woff2': 'font/woff2',
    'ico': 'image/x-icon',
    'wasm': 'application/wasm',
  };
  final server =
      await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('serving $root on http://127.0.0.1:$port');
  await for (final req in server) {
    final p = req.uri.path == '/' ? '/index.html' : req.uri.path;
    final f = File(
        '$root${p.replaceAll('/', Platform.pathSeparator)}');
    if (f.existsSync()) {
      final ext = f.path.contains('.') ? f.path.split('.').last : '';
      req.response.headers.contentType =
          ContentType.parse(types[ext] ?? 'application/octet-stream');
      req.response.add(await f.readAsBytes());
      await req.response.close();
    } else {
      req.response.statusCode = 404;
      await req.response.close();
    }
  }
}
