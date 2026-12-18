# 나만의 레시피 (MyRecipe)

Flutter로 만든 개인 레시피 관리 앱입니다. 서버 없이 기기 안에 저장합니다.

## 기능
- **카테고리별 목록**: 메인 화면 상단 탭(전체 / 한식 / 양식 … / 미분류), 이름·재료 검색
- **로컬 저장**: SQLite(`sqflite`) + 앱 전용 폴더의 사진 파일
- **간편 입력**
  - 사진: 촬영 또는 갤러리 다중 선택, 첫 사진이 대표 사진
  - 재료: 이름 / 양 / 단위(ml · g · T(큰술) · t(작은술)) 한 번 탭으로 선택
  - `간장 2T`, `물 500ml` 처럼 재료 칸에 한 줄로 쓰고 엔터 → 자동으로 나눠 넣고 다음 줄로 이동
  - 내용(만드는 법) 자유 입력
- **PDF**: 레시피 상세 화면에서 PDF 공유(카카오톡·메일 등) / PDF로 저장
- **WebDAV 백업·복원**: Nextcloud, 시놀로지 NAS, InfiniCLOUD 등에 전체 데이터(zip) 백업, 목록에서 골라 복원

## 실행
```bash
flutter pub get
flutter run
```

## 참고
- PDF 한글 폰트: `assets/fonts/`에 `NotoSansKR-Regular.ttf`를 넣으면 오프라인에서도 PDF 생성 가능.
  없으면 처음 한 번 Google Fonts에서 받아 캐시합니다.
- WebDAV 비밀번호는 `flutter_secure_storage`(Android Keystore / iOS Keychain)에 저장됩니다.
- 사설 NAS의 `http://` 주소를 쓸 수 있도록 Android cleartext, iOS ATS 예외를 켜 두었습니다.
  `https`만 쓴다면 `AndroidManifest.xml`의 `usesCleartextTraffic`, `Info.plist`의 `NSAppTransportSecurity`를 지우세요.

## 구조
```
lib/
  main.dart
  models/recipe.dart            레시피·재료·카테고리 모델
  data/recipe_db.dart           SQLite
  data/recipe_store.dart        화면 상태(ChangeNotifier)
  services/image_storage.dart   사진 파일 보관
  services/pdf_service.dart     PDF 생성·저장·공유
  services/backup_service.dart  WebDAV 백업·복원
  screens/                      메인, 상세, 입력, 카테고리 관리, 백업 화면
```
