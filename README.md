# Naming

한국어 | [English](README.en.md)

여러 파일과 폴더의 이름을 미리 확인하고 한 번에 바꾸는 macOS 앱입니다.

**공개 버전: v0.1.0 프리릴리스** · v0.2.0 배포 준비 중. 사용 중 문제가 생길 수 있으니 중요한 파일은 복사본으로 먼저 확인해 주세요.

## 주요 기능

- 글자 바꾸기, 추가·삭제, 숫자 정리, 번호 붙이기, 확장자 변경
- 바뀔 이름 미리보기와 마지막 작업 되돌리기
- 파일과 폴더 탐색, 복사본 또는 별도 폴더에 저장
- Windows에서 한글 이름이 잘 보이도록 이름 형식 변환
- 새 버전 자동 확인과 앱 안에서 업데이트 설치 (Sparkle)

앱에서 새 버전을 확인하고 업데이트가 있으면 설치를 안내합니다. 메뉴의 **Naming → 업데이트 확인…**에서도 확인할 수 있습니다. 자동 업데이트는 Sparkle이 포함된 새 버전부터 사용할 수 있습니다.

파일을 옮기는 방법이나 저장 장치에 따라 한글 이름의 형식이 다시 바뀔 수 있습니다. 중요한 파일은 복사본으로 먼저 확인해 주세요.

## 다운로드

[GitHub 릴리스 페이지](https://github.com/OGVR/Naming/releases)에서 설치 파일을 받아 열고, Naming 앱을 Applications 폴더로 끌어놓으세요. 공개된 v0.1.0 배포 파일은 Apple 개발자 서명과 공증을 받았습니다.

## 의견을 들려주세요

Naming을 더 편리하게 만들 수 있도록 다양한 의견을 기다리고 있습니다. 사용하면서 불편했던 점, 발견한 오류, 추가하고 싶은 기능을 [GitHub 이슈](https://github.com/OGVR/Naming/issues)에 편하게 남겨 주세요.

## 개발용 앱 실행

Apple Silicon Mac의 macOS 12 이상과 Xcode 또는 Xcode Command Line Tools가 필요합니다. 터미널에서 이 프로젝트 폴더로 이동한 뒤 실행하세요.
처음 빌드할 때 Sparkle을 내려받아 무결성을 확인합니다.

```sh
./scripts/build.sh
```

완료되면 `build/Naming.app`을 Finder에서 엽니다. 기존 앱은 덮어쓰지 않으므로, 다시 빌드할 때는 `build/Naming.app`을 먼저 옮기거나 삭제해 주세요.

## 기능 확인

```sh
./scripts/check.sh
```

임시 파일로 폴더 구조, 기존 파일 보호, 작업 실패와 되돌리기, 한글 이름 형식 등을 확인합니다. 화면 조작과 모든 저장 장치에서의 동작은 별도로 확인해야 합니다.

## 폴더 구성

- `Naming.swift`: 앱 소스 코드
- `Info.plist`: 앱 이름과 버전 등 설정
- `assets/`: 앱 아이콘과 후원 화면의 QR 이미지
- `scripts/`: 개발용 빌드와 확인 도구
- `tests/`: 파일 처리 안전 확인 코드
- `build/`: 개발용 빌드 결과물 (GitHub에 올라가지 않음)
- `local-artifacts/`: 이전 앱과 설치 파일의 로컬 보관함 (GitHub에 올라가지 않음)

## 배포 전 확인

자동 업데이트를 배포하려면 다음 작업이 필요합니다.

1. Sparkle이 포함된 앱을 Developer ID로 서명하고 공증한 뒤 첫 버전을 배포합니다. 기존 0.1.0 사용자는 다운로드 페이지에서 이 버전을 직접 설치해야 합니다.
2. 다음 버전부터 `CFBundleShortVersionString`과 `CFBundleVersion`을 올리고, 서명·공증한 앱을 ZIP 또는 DMG로 만듭니다.
3. 배포 파일을 별도 폴더에 넣고 `build/sparkle-2.10.1/bin/generate_appcast --account naming-updates --download-url-prefix https://github.com/OGVR/Naming/releases/download/태그/ 폴더경로`를 실행합니다. 기존 업데이트를 유지하려면 현재 `appcast.xml`도 그 폴더에 넣습니다.
4. 생성된 배포 파일을 GitHub 릴리스에 올리고, 생성된 `appcast.xml`을 저장소의 `main`에 반영합니다. 게시 후 실제 앱에서 설치까지 확인합니다.

업데이트 서명 키는 이 Mac의 키체인에 `naming-updates` 계정으로 보관됩니다. 키를 안전하게 백업하고 다른 사람에게 공개하지 마세요. 키를 잃으면 기존 앱의 업데이트를 서명할 수 없습니다. 공개 키는 `Info.plist`에 들어 있습니다.

개발용 빌드는 로컬 서명만 사용하므로, 다른 사람에게 배포하기 전에는 배포용 빌드를 만들고 Apple Developer ID 서명과 공증, 실제 설치 및 실행을 확인해야 합니다. 앱 식별자(`com.naming.localapp`)와 버전도 배포 전에 확인해 주세요.

의견과 수정 제안은 [참여 안내](CONTRIBUTING.md), 보안 문제 제보는 [보안 안내](SECURITY.md)를 확인해 주세요.

## 라이선스

Naming은 [MIT 라이선스](LICENSE)로 공개되어 있습니다. 라이선스와 저작권 표시를 포함하면 누구나 코드를 사용하고 수정할 수 있습니다.
