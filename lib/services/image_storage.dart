import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// 레시피 사진을 앱 전용 폴더(documents/images)에 보관한다.
/// DB에는 파일 이름만 저장하므로 백업/복원 시 기기가 바뀌어도 경로가 깨지지 않는다.
class ImageStorage {
  ImageStorage._();

  static late Directory _dir;
  static const _uuid = Uuid();

  static Directory get directory => _dir;

  /// [baseDir] 는 테스트용. 기본값은 앱 문서 폴더
  static Future<void> init({Directory? baseDir}) async {
    final docs = baseDir ?? await getApplicationDocumentsDirectory();
    _dir = Directory(p.join(docs.path, 'images'));
    if (!await _dir.exists()) await _dir.create(recursive: true);
  }

  static File fileFor(String name) => File(p.join(_dir.path, name));

  /// 촬영/선택한 사진을 앱 폴더로 복사하고 새 파일 이름을 돌려준다.
  static Future<String> import(XFile picked) async {
    var ext = p.extension(picked.path).toLowerCase();
    if (ext.isEmpty) ext = '.jpg';
    final name = '${_uuid.v4()}$ext';
    await picked.saveTo(fileFor(name).path);
    return name;
  }

  static Future<void> writeBytes(String name, Uint8List bytes) =>
      fileFor(_safeName(name)).writeAsBytes(bytes, flush: true);

  static Future<void> delete(String name) async {
    final f = fileFor(name);
    if (await f.exists()) await f.delete();
  }

  static Future<void> deleteAll(Iterable<String> names) async {
    for (final n in names) {
      await delete(n);
    }
  }

  /// 어떤 레시피에서도 참조하지 않는 사진 파일을 정리한다.
  static Future<void> removeUnreferenced(Set<String> referenced) async {
    await for (final entity in _dir.list()) {
      if (entity is File && !referenced.contains(p.basename(entity.path))) {
        await entity.delete();
      }
    }
  }

  /// 백업 파일 안의 이름이 폴더 밖을 가리키지 못하도록 파일 이름만 남긴다.
  static String _safeName(String name) => p.basename(name);
}
