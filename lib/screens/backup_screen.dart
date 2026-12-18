import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/recipe_store.dart';
import '../services/backup_service.dart';

/// WebDAV 서버 설정 + 전체 데이터 백업/복원
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _folder = TextEditingController(text: 'MyRecipe');

  bool _loading = true;
  bool _obscure = true;

  /// 진행 중인 작업 설명. null 이면 대기 상태
  String? _busy;
  double? _progress;
  List<BackupEntry>? _backups;

  @override
  void initState() {
    super.initState();
    BackupService.loadConfig().then((c) {
      if (!mounted) return;
      setState(() {
        _url.text = c.url;
        _user.text = c.user;
        _password.text = c.password;
        _folder.text = c.folder;
        _loading = false;
      });
      if (c.isComplete) _refreshList(silent: true);
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _password.dispose();
    _folder.dispose();
    super.dispose();
  }

  WebDavConfig get _config => WebDavConfig(
    url: _url.text,
    user: _user.text,
    password: _password.text,
    folder: _folder.text,
  );

  /// 작업 공통 처리: 설정 저장 → 실행 → 오류 메시지
  Future<T?> _run<T>(
    String label,
    Future<T> Function(WebDavConfig c) task, {
    bool silent = false,
    bool needsServer = true,
  }) async {
    final c = _config;
    if (needsServer && !c.isComplete) {
      _show('WebDAV 주소를 입력해 주세요.');
      return null;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = label;
      _progress = null;
    });
    try {
      if (needsServer) await BackupService.saveConfig(c);
      return await task(c);
    } catch (e) {
      if (!silent) _show('$label 실패: ${_describe(e)}');
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _busy = null;
          _progress = null;
        });
      }
    }
  }

  String _describe(Object e) {
    final s = e.toString();
    if (s.contains('401')) return '아이디 또는 비밀번호가 올바르지 않아요.';
    if (s.contains('404')) return '주소 또는 폴더를 찾을 수 없어요.';
    if (s.contains('SocketException') || s.contains('connection') || s.contains('XMLHttpRequest')) {
      return kIsWeb
          ? '서버에 연결할 수 없어요. 브라우저에서는 서버가 CORS를 허용해야 해요.'
          : '서버에 연결할 수 없어요. 주소와 네트워크를 확인해 주세요.';
    }
    if (e is FormatException) return e.message;
    return s;
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _onProgress(double p) {
    if (mounted) setState(() => _progress = p);
  }

  Future<void> _test() async {
    final ok = await _run('연결 확인', (c) async {
      await BackupService.testConnection(c);
      return true;
    });
    if (ok == true) {
      _show('연결되었어요.');
      _refreshList();
    }
  }

  Future<void> _refreshList({bool silent = false}) async {
    final list = await _run('목록 불러오기', BackupService.listBackups, silent: silent);
    if (list != null && mounted) setState(() => _backups = list);
  }

  Future<void> _backup() async {
    final store = context.read<RecipeStore>();
    final name = await _run('백업', (c) => BackupService.backup(c, store, onProgress: _onProgress));
    if (name != null) {
      _show('백업했어요: $name');
      _refreshList();
    }
  }

  Future<void> _restore(BackupEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 백업으로 복원할까요?'),
        content: Text(
          '${_dateLabel(e)}\n\n'
          '지금 기기에 있는 모든 레시피·카테고리·사진이 백업 내용으로 바뀌어요. '
          '현재 데이터가 필요하면 먼저 백업해 두세요.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('복원')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final store = context.read<RecipeStore>();
    final done = await _run('복원', (c) async {
      await BackupService.restore(c, e, store, onProgress: _onProgress);
      return true;
    });
    if (done == true) _show('복원했어요. 레시피 ${store.recipes.length}개');
  }

  Future<void> _deleteBackup(BackupEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('서버에서 백업 삭제'),
        content: Text('${e.name}\n\n서버에서 이 백업 파일을 삭제할까요? 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await _run('삭제', (c) async {
      await BackupService.deleteBackup(c, e);
      return true;
    });
    if (done == true) _refreshList();
  }

  Future<void> _exportFile() async {
    final store = context.read<RecipeStore>();
    final name = await _run('파일로 백업', (_) => BackupService.exportToFile(store), needsServer: false);
    if (name != null) _show('백업 파일을 저장했어요: $name');
  }

  Future<void> _importFile() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('백업 파일로 복원할까요?'),
        content: const Text('지금 기기에 있는 모든 레시피·카테고리·사진이 선택한 백업 파일 내용으로 바뀌어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('파일 선택')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final store = context.read<RecipeStore>();
    final done = await _run(
      '파일에서 복원',
      (_) => BackupService.importFromFile(store),
      needsServer: false,
    );
    if (done == true) _show('복원했어요. 레시피 ${store.recipes.length}개');
  }

  String _dateLabel(BackupEntry e) {
    final m = RegExp(r'(\d{8})_(\d{6})').firstMatch(e.name);
    final date = m == null
        ? e.modified
        : DateFormat('yyyyMMddHHmmss').tryParse('${m.group(1)}${m.group(2)}');
    return date == null ? e.name : DateFormat('yyyy년 M월 d일 HH:mm').format(date);
  }

  String _sizeLabel(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _busy != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('백업 / 복원'),
        bottom: busy
            ? PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(value: _progress),
              )
            : null,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
              children: [
                if (kIsWeb) ...[
                  Card.filled(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        '웹 버전의 레시피는 서버가 아니라 지금 쓰는 브라우저 안에만 저장돼요. '
                        '같은 브라우저, 같은 주소로 다시 열면 그대로 남아 있어요. '
                        '다른 브라우저나 시크릿 창, 다른 주소(예: localhost ↔ 127.0.0.1)에서는 보이지 않고, '
                        '브라우저의 사이트 데이터를 지우면 함께 지워지니 가끔 파일로 백업해 두세요.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                Text(
                  'WebDAV 서버',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Nextcloud, 시놀로지 NAS, InfiniCLOUD 등 WebDAV를 지원하는 저장소에 '
                  '레시피와 사진 전체를 zip 파일로 백업해요.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (kIsWeb) ...[
                  const SizedBox(height: 12),
                  Card.filled(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        '웹 버전에서는 브라우저 보안 정책(CORS) 때문에 서버가 이 사이트의 접근을 '
                        '허용해야 WebDAV를 쓸 수 있어요. 허용되지 않으면 아래 [파일로 백업 / 복원]을 이용하세요.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _url,
                  enabled: !busy,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '서버 주소',
                    hintText: 'https://example.com/remote.php/dav/files/아이디/',
                    prefixIcon: Icon(Icons.link),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _user,
                  enabled: !busy,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '아이디',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  enabled: !busy,
                  obscureText: _obscure,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: '비밀번호 (앱 비밀번호 권장)',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _folder,
                  enabled: !busy,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '백업 폴더',
                    prefixIcon: Icon(Icons.folder_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _test,
                        icon: const Icon(Icons.wifi_tethering),
                        label: const Text('연결 확인'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy ? null : _backup,
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: const Text('지금 백업'),
                      ),
                    ),
                  ],
                ),
                if (busy) ...[
                  const SizedBox(height: 12),
                  Text(
                    _progress == null
                        ? '$_busy 중…'
                        : '$_busy 중… ${(_progress! * 100).toStringAsFixed(0)}%',
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '서버의 백업',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      tooltip: '새로고침',
                      onPressed: busy ? null : _refreshList,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (_backups == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('서버 정보를 입력하고 [연결 확인]을 눌러 주세요.'),
                  )
                else if (_backups!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('아직 백업이 없어요.'),
                  )
                else
                  for (final e in _backups!)
                    Card.outlined(
                      child: ListTile(
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text(_dateLabel(e)),
                        subtitle: Text(_sizeLabel(e.size)),
                        onTap: busy ? null : () => _restore(e),
                        trailing: PopupMenuButton<String>(
                          enabled: !busy,
                          onSelected: (v) => v == 'restore' ? _restore(e) : _deleteBackup(e),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'restore', child: Text('이 백업으로 복원')),
                            PopupMenuItem(value: 'delete', child: Text('서버에서 삭제')),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 32),
                Text(
                  '파일로 백업 / 복원',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '서버 없이 백업 zip 파일을 직접 저장하거나, 저장해 둔 파일에서 복원해요. '
                  'WebDAV 백업과 같은 형식이라 서로 호환돼요.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _exportFile,
                        icon: const Icon(Icons.save_alt),
                        label: const Text('파일로 저장'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _importFile,
                        icon: const Icon(Icons.file_open_outlined),
                        label: const Text('파일에서 복원'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
