# 나만의 레시피 (MyRecipe)

Flutter로 만든 개인 레시피 관리 앱입니다(Android · iOS · Web). 서버 없이 기기(브라우저) 안에 저장합니다.

## 기능
- **카테고리별 목록**: 메인 화면 상단 탭(전체 / 한식 / 양식 … / 미분류), 이름·재료 검색
- **로컬 저장**: 모바일은 SQLite(`sqflite`) + 앱 전용 폴더의 사진 파일, 웹은 IndexedDB(`sembast_web`)
- **간편 입력**
  - 대표 사진: 촬영 또는 갤러리에서 1장 (목록·상세·PDF 맨 위)
  - 재료: 이름 / 양 / 단위(ml · g · T(큰술) · t(작은술) · 컵 · 개) 한 번 탭으로 선택 (좁은 폰에서는 단위가 아랫줄)
  - `간장 2T`, `물 500ml`, `계란 3개`, `물 2컵` 처럼 재료 칸에 한 줄로 쓰고 엔터 → 자동으로 나눠 넣고 다음 줄로 이동
  - 자주 쓰는 재료(간장, 고추장, 설탕 …)를 골라 한 번에 추가
  - 내용(만드는 법): [내용 추가] / [이미지 추가]로 글 단락과 사진을 원하는 순서로 쌓기
- **PDF**: 레시피 상세 화면에서 PDF 공유(카카오톡·메일 등) / PDF로 저장
  (1쪽 메뉴 이름·대표 사진, 2쪽 재료, 3쪽부터 만드는 법)
- **WebDAV 백업·복원**: Nextcloud, 시놀로지 NAS, InfiniCLOUD 등에 전체 데이터(zip) 백업, 목록에서 골라 복원
- **파일 백업·복원**: 같은 zip을 기기 파일로 저장하거나 파일에서 복원 (WebDAV 백업과 호환)

## 실행
```bash
flutter pub get
flutter run              # 연결된 Android/iOS 기기
```

### 웹에서 테스트
```bash
flutter run -d chrome    # 개발 모드로 Chrome에서 실행
# 또는 빌드해서 띄우기
flutter build web
dart run tool/serve_web.dart   # http://localhost:8080
```
- 웹 데이터는 서버가 아니라 브라우저의 IndexedDB에 저장됩니다. 앱이 시작할 때 영구 저장소를 요청해
  저장 공간이 부족해도 브라우저가 임의로 지우지 않게 합니다.
- 저장소는 **브라우저·주소별로 따로**입니다. `localhost:8080`과 `127.0.0.1:8080`, 시크릿 창, 다른 브라우저에서는
  서로의 레시피가 보이지 않습니다. 사이트 데이터를 지우면 함께 지워지니 가끔 파일 백업을 해 두세요.
- `flutter run -d chrome`(VS Code의 Chrome/Edge 실행 포함)은 Flutter가 만든 **임시 프로필**로 브라우저를 띄웁니다.
  브라우저를 정상 종료하지 않고 디버깅을 중지하면 저장한 레시피가 사라질 수 있습니다. 데이터를 남기며 테스트하려면
  `flutter run -d web-server --web-port 8080`으로 실행하고 평소 쓰는 브라우저에서 `http://localhost:8080`을 여세요.
- PDF 저장·공유와 파일 백업은 브라우저 다운로드로 동작합니다.
- 화면의 한글은 `web/fonts/`의 Noto Sans KR(한글·영문·기호만 남긴 woff2, 약 0.7MB×2)을 첫 화면 전에 불러와 그립니다.
  폰트 원본을 바꾸면 `python tool/make_web_fonts.py`(fonttools, brotli 필요)로 다시 만드세요.
- 브라우저에서 WebDAV를 쓰려면 서버가 CORS를 허용해야 합니다. 허용되지 않으면 파일 백업·복원을 이용하세요.

## 릴리즈 빌드

### Android 서명 키 (처음 한 번)
스토어에 올리거나 업데이트를 이어서 내려면 같은 서명 키가 계속 필요합니다.
```powershell
powershell -ExecutionPolicy Bypass -File tool\create_keystore.ps1
```
- 비밀번호(영문·숫자·기호 6자 이상)를 입력하면 `android/keystore/my_recipe-release.jks`와
  `android/key.properties`가 만들어집니다. 둘 다 git에 올라가지 않습니다.
- **키스토어 파일과 비밀번호를 따로 백업하세요.** 잃어버리면 같은 앱으로 업데이트할 수 없습니다.
- 이미 키가 있다면 `android/key.properties.example`을 `key.properties`로 복사해 값을 채워도 됩니다.
- `key.properties`가 없으면 릴리즈 빌드를 디버그 키로 서명합니다(기기 설치 테스트용, 스토어 업로드 불가).

### 빌드
```bash
flutter build apk --release                  # 모든 기기용 APK 하나 (약 70MB)
flutter build apk --release --split-per-abi  # 기기 종류별 APK (각 약 27MB, 대부분 폰은 arm64-v8a)
flutter build appbundle --release            # Play 스토어 업로드용 AAB
flutter build web --release                  # 웹 (build/web 을 정적 호스팅)
```
- 결과물: `build/app/outputs/flutter-apk/`, `build/app/outputs/bundle/release/`, `build/web/`
- 버전은 `pubspec.yaml`의 `version: 1.0.0+1`(이름+빌드 번호)을 올리면 됩니다. 스토어에 다시 올릴 때는 `+` 뒤 숫자를 늘려야 합니다.
- 릴리즈 빌드는 R8로 코드·리소스를 줄입니다(`android/app/proguard-rules.pro`).
- iOS 릴리즈(`flutter build ipa`)는 macOS + Xcode에서 Apple 개발자 계정으로 서명해야 합니다.

## 앱 아이콘
- 원본: `assets/icon/` (주황 바탕 + 김이 나는 그릇). `tool/make_app_icon.py`(Python + Pillow)로 그립니다.
- Android(적응형·Android 13 테마 아이콘 포함), iOS, 웹 아이콘은 `flutter_launcher_icons.yaml` 설정으로 생성합니다.
```bash
python tool/make_app_icon.py        # 원본 다시 그리기 (모양을 바꿀 때만)
dart run flutter_launcher_icons     # 플랫폼별 아이콘 생성
```
- 생성 도구가 `ios/Runner.xcodeproj/project.pbxproj`의 `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS`를
  `AppIcon`으로 바꾸는 경우가 있습니다. 그 변경은 되돌리세요(`git checkout -- ios/Runner.xcodeproj/project.pbxproj`).

## 참고
- PDF 한글 폰트: `assets/fonts/NotoSansKR-Regular.ttf`, `NotoSansKR-Bold.ttf`(SIL OFL 1.1)를 앱에 포함해
  오프라인에서도 PDF를 만듭니다.
- WebDAV 비밀번호는 `flutter_secure_storage`(Android Keystore / iOS Keychain)에 저장됩니다.
- 사설 NAS의 `http://` 주소를 쓸 수 있도록 Android cleartext, iOS ATS 예외를 켜 두었습니다.
  `https`만 쓴다면 `AndroidManifest.xml`의 `usesCleartextTraffic`, `Info.plist`의 `NSAppTransportSecurity`를 지우세요.

## 구조
```
lib/
  main.dart
  models/recipe.dart            레시피·재료·카테고리 모델
  data/recipe_db.dart           저장소 인터페이스 (플랫폼별 구현 선택)
  data/recipe_db_sqflite.dart   모바일: SQLite
  data/recipe_db_sembast.dart   웹: IndexedDB(sembast)
  data/recipe_store.dart        화면 상태(ChangeNotifier)
  services/image_storage.dart   사진 보관 (모바일: 파일, 웹: IndexedDB)
  services/pdf_service.dart     PDF 생성·저장·공유
  services/backup_service.dart  WebDAV 백업·복원
  screens/                      메인, 상세, 입력, 카테고리 관리, 백업 화면
tool/serve_web.dart             build/web 로컬 서버
tool/create_keystore.ps1        Android 릴리즈 서명 키 만들기
tool/make_app_icon.py           앱 아이콘 원본 그리기
tool/make_web_fonts.py          웹 화면용 한글 폰트 만들기
```
