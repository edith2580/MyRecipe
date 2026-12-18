import 'persistent_storage_stub.dart'
    if (dart.library.js_interop) 'persistent_storage_web.dart'
    as impl;

/// 웹: 브라우저에 이 사이트 데이터(IndexedDB)를 영구 저장소로 지정해 달라고 요청한다.
/// 기본 '임시(best-effort)' 저장소는 저장 공간이 부족할 때 브라우저가 지울 수 있다.
/// 결과: true(영구), false(거절), null(지원하지 않음 / 모바일).
Future<bool?> requestPersistentStorage() => impl.requestPersistentStorage();
