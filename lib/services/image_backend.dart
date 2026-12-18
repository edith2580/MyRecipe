import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:sembast/blob.dart';
import 'package:sembast/sembast.dart';

/// 사진 바이트를 이름으로 보관하는 저장소
abstract interface class ImageBackend {
  ImageProvider provider(String name);
  Future<Uint8List?> read(String name);
  Future<void> write(String name, Uint8List bytes);
  Future<void> delete(String name);
  Future<Set<String>> names();
}

/// sembast(웹에서는 IndexedDB)에 사진을 Blob 으로 보관한다.
/// Image 위젯은 동기적으로 그려야 하므로 시작할 때 모든 사진을 메모리에 올려 둔다.
class SembastImageBackend implements ImageBackend {
  SembastImageBackend._(this._db, this._cache);

  static final _store = StoreRef<String, Blob>('photos');
  static final _empty = Uint8List(0);

  final Database _db;
  final Map<String, Uint8List> _cache;

  static Future<SembastImageBackend> open(Database db) async {
    final records = await _store.find(db);
    return SembastImageBackend._(db, {for (final r in records) r.key: r.value.bytes});
  }

  @override
  ImageProvider provider(String name) => MemoryImage(_cache[name] ?? _empty);

  @override
  Future<Uint8List?> read(String name) async => _cache[name];

  @override
  Future<void> write(String name, Uint8List bytes) async {
    await _store.record(name).put(_db, Blob(bytes));
    _cache[name] = bytes;
  }

  @override
  Future<void> delete(String name) async {
    await _store.record(name).delete(_db);
    _cache.remove(name);
  }

  @override
  Future<Set<String>> names() async => _cache.keys.toSet();
}
