# Pragtical RT 3.16.0.2

Surface RT의 Windows RT 8.1 데스크톱용 Pragtical입니다. `upstream/winrt-arm32`를 기준으로 설치판과 포터블판을 함께 제공합니다. 패키지 버전은 `3.16.0.2`이며 편집기가 표시하는 버전은 실기에서 검증한 `3.16.0-jit (git-d9d03026)`입니다.

## 설치와 실행

타사 ARM32 데스크톱 앱을 실행할 수 있게 구성된 Windows RT 8.1 기기가 필요합니다.

- **설치판** `pragtical-rt-3.16.0.2-winrt81-arm32.zip` 전체를 풀고 `setup.exe`를 실행합니다. 시작 화면에서 **Pragtical WinRT LuaJIT**를 엽니다.
- **포터블판** `pragtical-rt-3.16.0.2-winrt81-arm32-portable.zip`을 쓰기 가능한 폴더에 풀고 `Pragtical-Portable.cmd`를 실행합니다. 설정과 플러그인은 같은 폴더의 `user`에 저장됩니다.

AI 대화가 필요하면 Plugin Manager에서 **Assistant**를 설치합니다. 공식 Assistant의 OpenAI 연결에는 API 키가 필요합니다.

업데이트는 편집기를 닫고 `setup.exe`를 다시 실행합니다. 제거는 제어판의 **프로그램 및 기능**에서 할 수 있습니다. 두 작업 모두 `%LOCALAPPDATA%\Pragtical WinRT LuaJIT\user`의 프로필을 보존합니다. 기존 `3.16.0.1` 포터블판의 설정을 옮기려면 기존 `user` 폴더를 백업한 뒤 필요한 파일을 새 프로필에 복사합니다.

## 포함 기능과 Surface RT 검증

- LuaJIT 2.1과 FFI를 포함합니다. 편집기는 인터프리터 모드로 시작합니다. Windows ARM용 네이티브 예외 언와인딩과 LuaJIT 프로파일러는 비활성화되어 있습니다.
- Plugin Manager와 ARM32 PPM, HTTPS 인증서 번들을 포함합니다.
- Surface RT에서 이 ZIP의 `setup.exe`로 일반 설치한 뒤 시작 화면에서 편집기를 실행했습니다. 같은 설치 파일을 쓴 r4 검증에서는 재설치·제거, 한글 입력 및 파일 저장·다시 열기, 프로젝트 검색, PPM과 검증된 HTTPS가 통과했습니다. 독립 LuaJIT의 FFI와 JIT 및 편집기의 별도 JIT HTTPS 검사도 통과했습니다. [실기 검증 기록](STATUS.md#release-baseline-and-31602-verification)

## English

This release targets Windows RT 8.1 ARM32 devices configured to run third-party desktop apps. To install, extract the ZIP, run `setup.exe`, then open **Pragtical WinRT LuaJIT** from the Start screen. Installation and launch passed on Surface RT. To use the portable edition, extract it to a writable folder and run `Pragtical-Portable.cmd`. Both editions include LuaJIT 2.1 with FFI, Plugin Manager, and a CA bundle for HTTPS.

## 패키징과 확인

두 판 모두 실기를 통과한 r4 ZIP의 편집기와 런타임을 사용합니다. ZIP에는 실행 안내, 빌드 정보, 파일별 체크섬이 들어 있습니다. 공개 릴리즈에는 각 ZIP의 `.sha256` 파일도 첨부합니다.

```sh
bash scripts/rt/package-winrt-release.sh \
  /path/to/pragtical-winrt-arm32-luajit-validation-r4.zip \
  95516627111d8a44b29892fb06e8e64951d764c623a4b7251431985143c021be \
  /path/to/pragtical-rt-3.16.0.2-winrt81-arm32.zip

bash scripts/rt/package-winrt-release.sh \
  /path/to/pragtical-winrt-arm32-luajit-validation-r4.zip \
  95516627111d8a44b29892fb06e8e64951d764c623a4b7251431985143c021be \
  /path/to/pragtical-rt-3.16.0.2-winrt81-arm32-portable.zip --portable
```
