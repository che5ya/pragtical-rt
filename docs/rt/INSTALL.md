# Windows RT 8.1 ARM32 설치형 검증

Surface RT에서 타사 ARM32 데스크톱 앱을 실행할 수 있는 환경을 대상으로 한다.
빌드는 Lua 5.4 편집기, 내장 HTTP·WebSocket, 그리고 별도로 실행되는 ARM32
PPM 2.0.0을 포함한다. 설치기는 관리자 권한 없이 현재 Windows 사용자에 설치한다.

## 빌드와 검증 ZIP

Windows RT 포팅용 LLVM-MinGW MSVCRT, Python 3, Meson, Ninja와 `dpkg-deb`,
`zip` 및 `unzip`이 필요하다. CA 번들은 `sources.lock.json`이 고정한 Debian
`ca-certificates` 패키지의 Mozilla 인증서로 재현한다.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
export PATH="$toolchain/bin:$PATH"
unset CFLAGS CXXFLAGS LDFLAGS PKG_CONFIG_PATH CMAKE_PREFIX_PATH
meson setup build-install-rt --cross-file toolchains/windows-rt-armv7.ini \
  --wrap-mode=forcefallback --buildtype=debugoptimized \
  -Dportable=true -Djit=false -Drenderer_backend=surface -Dnet=true -Dppm=true \
  -Dopus:rtcd=disabled
meson compile -C build-install-rt
scripts/rt/package-arm32-install.sh "$toolchain" build-install-rt \
  /path/to/ca-certificates_20250419+deb13u1_all.deb \
  build-rt-smoke/pragtical-winrt-arm32-install-validation.zip
```

`rt-port`에서는 마지막 인자로 검증한 `pragtical-rt-3.16.0.1-winrt81-arm32.zip`을
추가한다. 이 ZIP에서 고정된 Assistant 플러그인을 가져오고, 포크의 OpenAI,
ChatGPT 및 Cursor 공급자는 현재 작업 트리에서 포함한다.

각 ZIP의 `setup.exe`와 `payload`를 같은 폴더에 푼다. `setup.exe`를 직접
실행하면 일반 설치를 하고, `Run-Install-Validation.cmd`를 실행하면 일반
설치와 별개인 Validation 사본을 설치한다. Windows RT LuaJIT 일반판은 시작 화면과
제어판에 `Pragtical`과 원본 아이콘을 표시한다. 기존 사용자 프로필의 위치는 그대로
사용한다. 호환성 검증에
기존 사용자의 설정, 인증 정보 또는 프로젝트는 필요하지 않다.

설치기는 앱 파일을 준비한 후 이전 앱 폴더와 교체한다. 사용자 프로필은 별도
폴더에 유지한다. 제거 시 앱 파일과 시작 메뉴·제어판 항목을 지우고, 사용자
프로필과 유지보수 도구는 보관한다. 검증 배치는 재설치 및 제거 후에도 표식
파일이 남아 있는지 확인한다. 에디터와 PPM은 공개 HTTPS 파일에 연결하고,
PPM의 검색·설치·업데이트·삭제는 함께 제공한 로컬 플러그인으로 검사한다.
실행 결과는 `winrt-install-validation.txt`에 기록한다.

## LuaJIT 설치 후보 빌드

Windows RT용 Thumb-2 VM, FFI와 JIT를 포함하는 별도 설치 후보를 만들 수 있다.
LuaJIT의 고정 리비전은 `b82d612fe6d4d9901e63cb9fb9d7ddd201b03180`이다.
패치는 Jernej Turnsek의 NuttX용 Thumb-2 백엔드를 이 리비전에 맞게 이식하고,
Windows ARM32용 COFF 어셈블리, ARMv7 VFP 명령과 FFI 콜백을 적용한다.
Pragtical에서 사용하는 Lua 5.2 호환 설정과 Windows UTF-8 래퍼도 함께 빌드한다.
[고정 LuaJIT 소스](https://github.com/LuaJIT/LuaJIT/tree/b82d612fe6d4d9901e63cb9fb9d7ddd201b03180)
· [NuttX 포팅 소스](https://github.com/apache/nuttx-apps/pull/1658)

LuaJIT VM 생성기는 대상과 같은 32비트 자료구조 오프셋을 계산해야 한다. 다음
명령은 Linux ARM hard-float로 생성기를 빌드하고 Cortex-A9 QEMU에서 실행한다.
GNU Make, Linux용 C 컴파일러, `arm-linux-gnueabihf-gcc`, `qemu-arm`,
ARM hard-float 라이브러리 경로와 기존 LLVM-MinGW가 필요하다. Meson이 만든
`subprojects/luajit` 체크아웃에 필요한 리비전이 있을 경우 두 번째 인자로
사용할 수 있다.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
git clone --branch v2.1 https://github.com/LuaJIT/LuaJIT /path/to/luajit
scripts/rt/build-luajit-thumb.sh "$toolchain" /path/to/luajit \
  arm-linux-gnueabihf-gcc qemu-arm /usr/arm-linux-gnueabihf build-luajit-rt

export PATH="$toolchain/bin:$PATH"
unset CFLAGS CXXFLAGS LDFLAGS PKG_CONFIG_PATH CMAKE_PREFIX_PATH
meson setup build-install-rt-jit --cross-file toolchains/windows-rt-armv7.ini \
  --cross-file build-luajit-rt/meson.ini --wrap-mode=forcefallback \
  --buildtype=debugoptimized -Dportable=true -Djit=true -Duse_system_lua=true \
  -Drenderer_backend=surface -Dnet=true -Dppm=true -Dopus:rtcd=disabled
meson compile -C build-install-rt-jit
scripts/rt/package-arm32-install.sh "$toolchain" build-install-rt-jit \
  /path/to/ca-certificates_20250419+deb13u1_all.deb \
  build-rt-smoke/pragtical-winrt-arm32-luajit-validation.zip --luajit build-luajit-rt
```

Surface RT에서는 후보 ZIP의 `Run-Install-Validation.cmd`를 한 번 실행한다.
독립 LuaJIT VM, 한글 파일명, FFI 인자·반환·콜백, JIT 루프와 분기를 검사한
후 편집기 및 PPM 검증으로 넘어간다. 편집기에서 한글 입력과 검색을 확인하고
종료하면 제거까지 검사한다. 결과는 `winrt-install-validation.txt` 한 파일에
모인다. LuaJIT 후보는 Lua 5.4 사본과 다른 앱 이름 및 프로필을 사용한다.

Windows ARM32 편집기는 LuaJIT 인터프리터 모드로 시작하고 FFI를 사용할 수
있다. 검증 배치는 편집기의 HTTPS 검사를 네이티브 JIT 모드에서도 별도로
실행한다. r4는 Surface RT에서 기본 편집기와 두 HTTPS 검사를 모두 통과했다.

이 후보는 Windows ARM용 네이티브 예외 언와인딩과 LuaJIT 프로파일러를 비활성화한다.
Lua의 `pcall`과 코루틴은 별도로 검증했다. Surface RT의 실행 결과와 지원 범위는
[STATUS.md](STATUS.md)에 기록한다.

## Surface RT에서 두 런타임을 한 번에 검증

두 검증 ZIP이 있으면 다음 명령으로 두 설치본을 하나로 묶을 수 있다.
편집기 바이너리, 런타임과 PPM은 각 입력 ZIP에서 가져온다.

```sh
scripts/rt/package-combined-validation.sh \
  build-rt-smoke/pragtical-winrt-arm32-luajit-validation.zip \
  build-rt-smoke/pragtical-winrt-arm32-install-validation.zip \
  build-rt-smoke/pragtical-winrt-arm32-combined-validation.zip
```

Surface RT에서 통합 ZIP 전체를 풀고 최상위 `Run-Install-Validation.cmd`를
실행한다. LuaJIT 편집기에서 한 번만 한글 입력, 저장, 검색과 Plugin Manager를
확인한다. 이어 Lua 5.4 설치, HTTPS, PPM과 제거는 자동으로 검사한다.
LuaJIT 단계에서 실패가 보고되어도 Lua 5.4 비교를 계속한다. 두 결과는 최상위
`winrt-install-validation.txt`에 기록한다.
