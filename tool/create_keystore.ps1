# 안드로이드 릴리즈 서명용 키스토어와 android/key.properties 를 만든다.
# 사용법 (프로젝트 폴더에서):  powershell -ExecutionPolicy Bypass -File tool\create_keystore.ps1
#
# 만들어지는 파일 (둘 다 git 에 올라가지 않음)
#   android/keystore/my_recipe-release.jks
#   android/key.properties
# 키스토어와 비밀번호를 잃어버리면 같은 앱으로 업데이트를 낼 수 없으니 꼭 따로 백업하세요.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$android = Join-Path $root 'android'
$keyDir = Join-Path $android 'keystore'
$jks = Join-Path $keyDir 'my_recipe-release.jks'
$props = Join-Path $android 'key.properties'
$alias = 'my_recipe'

if (Test-Path $jks) { throw "이미 키스토어가 있습니다: $jks (덮어쓰지 않습니다)" }
if (Test-Path $props) { throw "이미 key.properties 가 있습니다: $props (덮어쓰지 않습니다)" }

# keytool 찾기: JAVA_HOME → PATH → Android Studio 내장 JDK
$candidates = @()
if ($env:JAVA_HOME) { $candidates += Join-Path $env:JAVA_HOME 'bin\keytool.exe' }
$onPath = Get-Command keytool -ErrorAction SilentlyContinue
if ($onPath) { $candidates += $onPath.Source }
$candidates += "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe"
$keytool = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $keytool) { throw 'keytool 을 찾지 못했습니다. JAVA_HOME 을 JDK 폴더로 설정한 뒤 다시 실행하세요.' }

function Read-Plain([string]$prompt) {
  $secure = Read-Host $prompt -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

$password = Read-Plain '키스토어 비밀번호 (영문/숫자/기호 6자 이상, 한글·공백 불가)'
if ($password.Length -lt 6) { throw '비밀번호는 6자 이상이어야 합니다.' }
# keytool(PKCS12)은 ASCII 가 아닌 비밀번호를 받지 않는다.
if ($password -notmatch '^[\x21-\x7E]+$') { throw '비밀번호에는 영문, 숫자, 기호만 쓸 수 있습니다 (한글·공백 불가).' }
if ($password -ne (Read-Plain '비밀번호 확인')) { throw '비밀번호가 서로 다릅니다.' }
$name = Read-Host '서명에 넣을 이름 (엔터: MyRecipe)'
if (-not $name) { $name = 'MyRecipe' }
$name = $name -replace '[,=+<>#;"\\]', ' '

New-Item -ItemType Directory -Force $keyDir | Out-Null
& $keytool -genkeypair -v -keystore $jks -storetype PKCS12 -alias $alias `
  -keyalg RSA -keysize 2048 -validity 10000 `
  -storepass $password -keypass $password -dname "CN=$name, C=KR"
if ($LASTEXITCODE -ne 0) { throw 'keytool 실행에 실패했습니다.' }

# .properties 에서 \ 는 이스케이프 문자이므로 두 번 쓴다.
$escaped = $password.Replace('\', '\\')
@(
  'storeFile=keystore/my_recipe-release.jks'
  "storePassword=$escaped"
  "keyAlias=$alias"
  "keyPassword=$escaped"
) | Set-Content -Path $props -Encoding ascii

Write-Host ''
Write-Host "키스토어: $jks"
Write-Host "설정 파일: $props"
Write-Host '키스토어 파일과 비밀번호를 안전한 곳에 꼭 백업하세요.'
