import 'web_fonts_stub.dart' if (dart.library.js_interop) 'web_fonts_web.dart' as impl;

/// 웹 화면에 쓰는 한글 폰트 이름. (모바일은 기기 기본 폰트를 그대로 쓴다)
const webFontFamily = 'NotoSansKR';

/// 웹: web/fonts 의 한글 폰트(Regular, Bold)를 내려받아 [webFontFamily] 로 등록한다.
/// 첫 화면 전에 끝내야 한글이 네모(□)로 깨졌다가 바뀌지 않는다. 실패하면 false.
Future<bool> loadWebFonts() => impl.loadWebFonts(webFontFamily);
