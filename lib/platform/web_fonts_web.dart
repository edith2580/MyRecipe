import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url);

extension type _Response._(JSObject _) implements JSObject {
  external bool get ok;
  external int get status;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// 상대 경로라서 다른 경로(--base-href)에 올려도 index.html 기준으로 찾는다.
/// index.html 의 <link rel="preload"> 와 같은 주소라 미리 받아 둔 파일을 그대로 쓴다.
const _files = ['fonts/NotoSansKR-Regular.woff2', 'fonts/NotoSansKR-Bold.woff2'];

Future<bool> loadWebFonts(String family) async {
  try {
    final loader = FontLoader(family);
    for (final path in _files) {
      loader.addFont(_download(path));
    }
    await loader.load();
    return true;
  } catch (e) {
    // 폰트를 못 받으면 Flutter 기본 동작(필요한 글자를 그때그때 받아 옴)으로 돌아간다.
    debugPrint('한글 폰트를 불러오지 못했어요: $e');
    return false;
  }
}

Future<ByteData> _download(String path) async {
  final response = await _fetch(path.toJS).toDart;
  if (!response.ok) throw StateError('$path: HTTP ${response.status}');
  final buffer = await response.arrayBuffer().toDart;
  return ByteData.view(buffer.toDart);
}
