// 빌드한 웹 버전(build/web)을 로컬에서 띄우는 간단한 정적 파일 서버.
//
//   flutter build web
//   dart run tool/serve_web.dart        # http://localhost:8080
//   dart run tool/serve_web.dart 9000   # 다른 포트
import 'dart:io';

const _types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript',
  '.mjs': 'text/javascript',
  '.wasm': 'application/wasm',
  '.json': 'application/json',
  '.css': 'text/css',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.pdf': 'application/pdf',
  '.ttf': 'font/ttf',
  '.woff2': 'font/woff2',
  '.otf': 'font/otf',
  '.bin': 'application/octet-stream',
  '.frag': 'application/octet-stream',
};

Future<void> main(List<String> args) async {
  final port = args.isEmpty ? 8080 : int.parse(args.first);
  final root = Directory('build/web').absolute;
  if (!root.existsSync()) {
    stderr.writeln('build/web 이 없어요. 먼저 `flutter build web` 을 실행하세요.');
    exit(1);
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('나만의 레시피 웹: http://localhost:$port');

  await for (final req in server) {
    // 브라우저 저장소(IndexedDB)는 주소마다 따로라서 127.0.0.1 로 열면 localhost 에서 저장한
    // 레시피가 안 보인다. 항상 같은 주소(localhost)를 쓰도록 넘긴다.
    if (req.requestedUri.host != 'localhost') {
      req.response.redirect(req.requestedUri.replace(host: 'localhost'));
      continue;
    }
    var path = Uri.decodeComponent(req.uri.path);
    if (path.endsWith('/')) path += 'index.html';
    final file = File('${root.path}$path');
    if (path.contains('..') || !file.existsSync()) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      continue;
    }
    final dot = path.lastIndexOf('.');
    final ext = dot < 0 ? '' : path.substring(dot);
    req.response.headers
      ..set(HttpHeaders.contentTypeHeader, _types[ext] ?? 'application/octet-stream')
      ..set(HttpHeaders.cacheControlHeader, 'no-cache');
    await req.response.addStream(file.openRead());
    await req.response.close();
    stdout.writeln('${req.method} ${req.uri.path}');
  }
}
