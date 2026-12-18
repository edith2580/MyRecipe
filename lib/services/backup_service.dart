import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

import '../data/recipe_store.dart';
import 'image_storage.dart';

class WebDavConfig {
  const WebDavConfig({
    required this.url,
    required this.user,
    required this.password,
    this.folder = 'MyRecipe',
  });

  final String url;
  final String user;
  final String password;

  /// 서버에서 백업 파일을 둘 폴더 (url 기준 상대 경로)
  final String folder;

  bool get isComplete => url.trim().isNotEmpty;

  String get folderPath {
    final f = folder.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    return f.isEmpty ? '/' : '/$f/';
  }
}

class BackupEntry {
  const BackupEntry({required this.name, required this.path, this.size, this.modified});

  final String name;
  final String path;
  final int? size;
  final DateTime? modified;
}

/// WebDAV(Nextcloud, Synology NAS, InfiniCLOUD 등)를 이용한 전체 데이터 백업/복원.
/// 백업 파일은 data.json(카테고리+레시피)과 images/ 폴더를 묶은 zip 이다.
class BackupService {
  BackupService._();

  static const _prefUrl = 'webdav_url';
  static const _prefUser = 'webdav_user';
  static const _prefFolder = 'webdav_folder';
  static const _secretPassword = 'webdav_password';
  static const _filePrefix = 'myrecipe_backup_';
  static const _secure = FlutterSecureStorage();

  // ---------- 설정 ----------

  static Future<WebDavConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return WebDavConfig(
      url: prefs.getString(_prefUrl) ?? '',
      user: prefs.getString(_prefUser) ?? '',
      folder: prefs.getString(_prefFolder) ?? 'MyRecipe',
      password: await _secure.read(key: _secretPassword) ?? '',
    );
  }

  static Future<void> saveConfig(WebDavConfig c) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUrl, c.url.trim());
    await prefs.setString(_prefUser, c.user.trim());
    await prefs.setString(_prefFolder, c.folder.trim());
    await _secure.write(key: _secretPassword, value: c.password);
  }

  static webdav.Client _client(WebDavConfig c) {
    final client = webdav.newClient(c.url.trim(), user: c.user.trim(), password: c.password);
    client.setConnectTimeout(15000);
    client.setSendTimeout(120000);
    client.setReceiveTimeout(120000);
    return client;
  }

  // ---------- 동작 ----------

  /// 접속 확인 + 백업 폴더 생성
  static Future<void> testConnection(WebDavConfig c) async {
    final client = _client(c);
    await client.ping();
    await client.mkdirAll(c.folderPath);
  }

  /// 전체 데이터를 zip 으로 묶어 업로드하고 업로드한 파일 이름을 돌려준다.
  static Future<String> backup(
    WebDavConfig c,
    RecipeStore store, {
    void Function(double progress)? onProgress,
  }) async {
    final zip = await buildZip(store);
    final client = _client(c);
    await client.mkdirAll(c.folderPath);
    final name = '$_filePrefix${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.zip';
    await client.write(
      '${c.folderPath}$name',
      zip,
      onProgress: (count, total) {
        if (total > 0) onProgress?.call(count / total);
      },
    );
    return name;
  }

  static Future<List<BackupEntry>> listBackups(WebDavConfig c) async {
    final client = _client(c);
    final files = await client.readDir(c.folderPath);
    final entries = [
      for (final f in files)
        if (f.isDir != true &&
            (f.name ?? '').startsWith(_filePrefix) &&
            (f.name ?? '').endsWith('.zip'))
          BackupEntry(
            name: f.name!,
            path: f.path ?? '${c.folderPath}${f.name}',
            size: f.size,
            modified: f.mTime,
          ),
    ];
    // 파일 이름에 시각이 들어 있으므로 이름 역순 = 최신순
    entries.sort((a, b) => b.name.compareTo(a.name));
    return entries;
  }

  static Future<void> deleteBackup(WebDavConfig c, BackupEntry e) => _client(c).remove(e.path);

  /// 선택한 백업으로 기기의 모든 레시피를 교체한다.
  static Future<void> restore(
    WebDavConfig c,
    BackupEntry e,
    RecipeStore store, {
    void Function(double progress)? onProgress,
  }) async {
    final bytes = await _client(c).read(
      e.path,
      onProgress: (count, total) {
        if (total > 0) onProgress?.call(count / total);
      },
    );
    await restoreFromZip(Uint8List.fromList(bytes), store);
  }

  // ---------- 파일로 백업 / 복원 (WebDAV 없이) ----------

  /// 백업 zip 을 기기(웹은 다운로드 폴더)에 저장한다. 취소하면 null.
  static Future<String?> exportToFile(RecipeStore store) async {
    final name = '$_filePrefix${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.zip';
    final uri = await FilePicker.saveFile(
      fileName: name,
      bytes: await buildZip(store),
      mimeType: 'application/zip',
      dialogTitle: '백업 파일 저장',
    );
    // 웹은 다운로드로 저장되며 위치를 돌려주지 않는다.
    return uri == null && !kIsWeb ? null : name;
  }

  /// 백업 zip 파일을 골라 복원한다. 파일을 고르지 않으면 false.
  static Future<bool> importFromFile(RecipeStore store) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
      dialogTitle: '백업 파일 선택',
    );
    if (files.isEmpty) return false;
    await restoreFromZip(await files.first.readAsBytes(), store);
    return true;
  }

  /// data.json + images/ 를 담은 백업 zip
  static Future<Uint8List> buildZip(RecipeStore store) async {
    final archive = Archive();
    archive.addFile(
      ArchiveFile.string(
        'data.json',
        const JsonEncoder.withIndent('  ').convert(store.exportData()),
      ),
    );
    for (final name in store.referencedPhotos) {
      final data = await ImageStorage.read(name);
      if (data != null) {
        // 사진은 이미 압축된 형식이라 다시 압축하지 않는다.
        archive.addFile(ArchiveFile.noCompress('images/$name', data.length, data));
      }
    }
    return ZipEncoder().encodeBytes(archive);
  }

  static Future<void> restoreFromZip(Uint8List zipBytes, RecipeStore store) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final dataFile = archive.findFile('data.json');
    if (dataFile == null) {
      throw const FormatException('백업 파일에 data.json 이 없습니다.');
    }
    final data = jsonDecode(utf8.decode(dataFile.content)) as Map<String, dynamic>;
    // 먼저 내용을 모두 검증한 뒤에 기기 데이터를 바꾼다.
    final (categories, recipes) = RecipeStore.parseBackup(data);

    for (final f in archive.files) {
      if (f.isFile && f.name.startsWith('images/')) {
        await ImageStorage.writeBytes(f.name.substring('images/'.length), f.content);
      }
    }
    await store.replaceAll(categories, recipes);
    await ImageStorage.removeUnreferenced(store.referencedPhotos);
  }
}
