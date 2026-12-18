import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'image_backend.dart';

Future<ImageBackend> createImageBackend({String? baseDirPath}) async {
  final base = baseDirPath ?? (await getApplicationDocumentsDirectory()).path;
  final dir = Directory(p.join(base, 'images'));
  if (!await dir.exists()) await dir.create(recursive: true);
  return FileImageBackend(dir);
}

/// Android / iOS: 앱 전용 폴더의 파일로 보관
class FileImageBackend implements ImageBackend {
  FileImageBackend(this.dir);

  final Directory dir;

  File _file(String name) => File(p.join(dir.path, name));

  @override
  ImageProvider provider(String name) => FileImage(_file(name));

  @override
  Future<Uint8List?> read(String name) async {
    final f = _file(name);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> write(String name, Uint8List bytes) => _file(name).writeAsBytes(bytes, flush: true);

  @override
  Future<void> delete(String name) async {
    final f = _file(name);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<Set<String>> names() async {
    final names = <String>{};
    await for (final e in dir.list()) {
      if (e is File) names.add(p.basename(e.path));
    }
    return names;
  }
}
