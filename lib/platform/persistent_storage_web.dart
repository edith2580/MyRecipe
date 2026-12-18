import 'dart:js_interop';

@JS('navigator')
external _Navigator get _navigator;

extension type _Navigator._(JSObject _) implements JSObject {
  external _StorageManager? get storage;
}

extension type _StorageManager._(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> persisted();
  external JSPromise<JSBoolean> persist();
}

Future<bool?> requestPersistentStorage() async {
  // localhost 나 https 가 아니면 navigator.storage 가 없다.
  final storage = _navigator.storage;
  if (storage == null) return null;
  try {
    if ((await storage.persisted().toDart).toDart) return true;
    return (await storage.persist().toDart).toDart;
  } catch (_) {
    return null;
  }
}
