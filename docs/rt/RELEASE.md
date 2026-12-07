# Pragtical RT 3.16.0.3

Surface RT의 Windows RT 8.1 데스크톱용 Pragtical입니다. 설치기와 시작 화면 바로가기, 제어판에 원본 이름과 아이콘을 적용했습니다. `upstream/winrt-arm32`를 기준으로 설치판과 포터블판을 함께 제공합니다.

## 설치와 실행

타사 ARM32 데스크톱 앱을 실행할 수 있게 구성된 Windows RT 8.1 기기가 필요합니다.

- **설치판** `pragtical-rt-3.16.0.3-winrt81-arm32.zip` 전체를 풀고 `setup.exe`를 실행합니다. 시작 화면에서 **Pragtical**을 엽니다.
- **포터블판** `pragtical-rt-3.16.0.3-winrt81-arm32-portable.zip`을 쓰기 가능한 폴더에 풀고 `pragtical.exe`를 실행합니다. 설정과 플러그인은 같은 폴더의 `user`에 저장됩니다.

AI 대화가 필요하면 Plugin Manager에서 **Assistant**를 설치합니다. 공식 Assistant의 OpenAI 연결에는 API 키가 필요합니다.

업데이트는 편집기를 닫고 `setup.exe`를 다시 실행합니다. 제거는 제어판의 **프로그램 및 기능**에서 할 수 있습니다. 두 작업 모두 `%LOCALAPPDATA%\Pragtical WinRT LuaJIT\user`의 프로필을 보존합니다. 기존 `3.16.0.1` 포터블판의 설정을 옮기려면 기존 `user` 폴더를 백업한 뒤 필요한 파일을 새 프로필에 복사합니다.

## 포함 기능과 Surface RT 검증

- LuaJIT 2.1과 FFI를 포함합니다. 편집기는 인터프리터 모드로 시작합니다. Windows ARM용 네이티브 예외 언와인딩과 LuaJIT 프로파일러는 비활성화되어 있습니다.
- Plugin Manager와 ARM32 PPM, HTTPS 인증서 번들을 포함합니다.
- Surface RT 사용자가 3.16.0.3 수정본의 동작을 확인했습니다. ARM32 에뮬레이터에서는 이전 설치에서 업데이트할 때 바로가기 교체와 프로필 보존을 확인했고, 포터블판의 `pragtical.exe` 직접 실행도 확인했습니다. [검증 기록](STATUS.md#31603-branding-and-portable-startup)

## English

This build targets Windows RT 8.1 ARM32 devices configured to run third-party desktop apps. To install, extract the ZIP, run `setup.exe`, then open **Pragtical** from the Start screen. To use the portable edition, extract it to a writable folder and run `pragtical.exe`. Both editions include LuaJIT 2.1 with FFI, Plugin Manager, and a CA bundle for HTTPS.

## 패키징과 확인

두 판 모두 `2904562c` 소스에서 빌드한 같은 편집기와 런타임을 사용합니다. ZIP에는 실행 안내, 빌드 정보, 파일별 체크섬이 들어 있습니다. 빌드와 검증 ZIP 생성 절차는 설치 문서에 있습니다. [설치 빌드](INSTALL.md#luajit-설치-후보-빌드)

```sh
bash scripts/rt/package-winrt-release.sh \
  /path/to/pragtical-winrt-arm32-branding-validation.zip \
  62a075eb41a69318213fa34c5cf445084c19631e537921fd031087ee806cbc0d \
  /path/to/pragtical-rt-3.16.0.3-winrt81-arm32.zip

bash scripts/rt/package-winrt-release.sh \
  /path/to/pragtical-winrt-arm32-branding-validation.zip \
  62a075eb41a69318213fa34c5cf445084c19631e537921fd031087ee806cbc0d \
  /path/to/pragtical-rt-3.16.0.3-winrt81-arm32-portable.zip --portable
```
