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
설치와 별개인 Validation 사본을 설치한다. 시작 메뉴 바로가기, 앱 제거 항목과
설치 경로는 `Pragtical WinRT`와 `Pragtical RT`를 구분한다. 호환성 검증에
기존 사용자의 설정, 인증 정보 또는 프로젝트는 필요하지 않다.

설치기는 앱 파일을 준비한 후 이전 앱 폴더와 교체한다. 사용자 프로필은 별도
폴더에 유지한다. 제거 시 앱 파일과 시작 메뉴·제어판 항목을 지우고, 사용자
프로필과 유지보수 도구는 보관한다. 검증 배치는 재설치 및 제거 후에도 표식
파일이 남아 있는지 확인한다. 에디터와 PPM은 공개 HTTPS 파일에 연결하고,
PPM의 검색·설치·업데이트·삭제는 함께 제공한 로컬 플러그인으로 검사한다.
실행 결과는 `winrt-install-validation.txt`에 기록한다.

## LuaJIT·FFI 상태

고정 LuaJIT `b82d612fe6d4d9901e63cb9fb9d7ddd201b03180`로 위 구성의
`-Djit=true` 교차 빌드를 재현하면 Meson의 `LUAJIT_TARGET` 검사에서 실패한다.
컴파일러의 실제 오류는 `lj_arch.h`의 `Only ARM EABI or iOS 3.0+ ABI is supported`다.
Windows용 `host/buildvm_peobj.c`의 대상은 x86, x64, ARM64다. Windows ARM32의
Thumb-2 VM, PE/COFF 재배치, 예외 처리와 FFI 호출·콜백을 구현 및 검증해야 한다.
현재 검증 ZIP은 Lua 5.4 실행 파일을 포함한다.

[고정 LuaJIT 소스](https://github.com/LuaJIT/LuaJIT/tree/b82d612fe6d4d9901e63cb9fb9d7ddd201b03180)
