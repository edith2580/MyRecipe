import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'image_backend.dart';
import 'image_backend_create_io.dart'
    if (dart.library.js_interop) 'image_backend_create_web.dart'
    as platform;

/// 레시피 사진 보관소.
/// - Android / iOS: 앱 전용 폴더(documents/images)의 파일
/// - Web: IndexedDB
/// DB에는 사진 이름만 저장하므로 백업/복원 시 기기가 바뀌어도 경로가 깨지지 않는다.
class ImageStorage {
  ImageStorage._();

  static late ImageBackend _backend;
  static const _uuid = Uuid();

  /// [baseDirPath] 는 모바일 테스트용 폴더. 기본값은 앱 문서 폴더
  static Future<void> init({String? baseDirPath}) async {
    _backend = await platform.createImageBackend(baseDirPath: baseDirPath);
  }

  /// 테스트에서 저장 방식을 직접 지정할 때
  @visibleForTesting
  static void useBackend(ImageBackend backend) => _backend = backend;

  /// 화면에 사진을 그릴 때 쓰는 ImageProvider (없는 사진이면 그리기 오류 → 대체 아이콘)
  static ImageProvider provider(String name) => _backend.provider(name);

  static Future<Uint8List?> read(String name) => _backend.read(name);

  /// 촬영/선택한 사진을 보관소로 복사하고 새 이름을 돌려준다.
  static Future<String> import(XFile picked) async {
    var ext = p.extension(picked.name).toLowerCase();
    if (ext.isEmpty || ext.length > 5) ext = '.jpg';
    final name = '${_uuid.v4()}$ext';
    await _backend.write(name, _standalone(await picked.readAsBytes()));
    return name;
  }

  static Future<void> writeBytes(String name, Uint8List bytes) =>
      _backend.write(_safeName(name), _standalone(bytes));

  static Future<void> delete(String name) => _backend.delete(name);

  static Future<void> deleteAll(Iterable<String> names) async {
    for (final n in names) {
      await delete(n);
    }
  }

  /// 어떤 레시피에서도 참조하지 않는 사진을 정리한다.
  static Future<void> removeUnreferenced(Set<String> referenced) async {
    for (final name in await _backend.names()) {
      if (!referenced.contains(name)) await _backend.delete(name);
    }
  }

  /// 더 큰 버퍼의 일부를 가리키는 바이트(예: zip 에서 꺼낸 사진)는 독립된 복사본으로 만든다.
  /// 웹은 보관한 바이트를 그대로 화면에 넘기는데, ImageDecoder 가 없는 브라우저
  /// (iPhone 의 Safari·Chrome 등)에서 Flutter 가 버퍼 전체를 사진으로 읽어 깨진 이미지가 된다.
  static Uint8List _standalone(Uint8List bytes) =>
      bytes.offsetInBytes == 0 && bytes.buffer.lengthInBytes == bytes.length
      ? bytes
      : Uint8List.fromList(bytes);

  /// 백업 파일 안의 이름이 폴더 밖을 가리키지 못하도록 파일 이름만 남긴다.
  static String _safeName(String name) => p.basename(name);
}
