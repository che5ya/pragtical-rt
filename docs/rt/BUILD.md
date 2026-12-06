# Pragtical RT 재현 빌드

## Linux 기준 빌드

고정 리비전 및 의존성은 [sources.lock.json](sources.lock.json)을 기준으로 한다.
포크 체크아웃에서 태그를 체크아웃하거나 리셋할 필요 없이 별도 검증 디렉터리를 사용한다.
Debian 13 x86_64에서 GCC/G++ 14.2, Python 3.12, Meson 1.12.0, Ninja 1.13.0,
CMake 4.2.0을 사용했다. Linux SDL 개발 패키지는
`libx11-dev libxext-dev libxcursor-dev libxi-dev libxrandr-dev libxss-dev
libasound2-dev libwayland-dev libxkbcommon-dev libegl-dev libgl-dev
wayland-protocols libdecor-0-dev`가 필요하다. 테스트에 `fontconfig`, Python 3,
OpenSSL CLI와 `tini`를 사용한다. 현재 Cloud에서는 이 도구가
`source /workspace/pragtical-env.sh`로 활성화되며, 환경 설치 설정은 검증된
apt 아카이브를 사용자 작업공간에 푼다.

아래 명령을 새 작업 디렉터리에서 Bash로 실행한다. `PROJECT`는 이 저장소의
절대 경로다. 디렉터리와 포터블 설치 프로필은 검증용으로만 사용한다.

```sh
set -eo pipefail
PROJECT=/workspace/pragtical-rt
git clone --depth 1 --branch v3.16.0 https://github.com/pragtical/pragtical.git pragtical-stable
git init pragtical-assistant
git -C pragtical-assistant fetch --depth=1 https://github.com/pragtical/assistant.git \
  90022e87bdddacf664d5c7b65cf9ced1752e6717
git -C pragtical-assistant checkout --detach FETCH_HEAD
baseline=$PWD
cd pragtical-stable
meson setup --wrap-mode=forcefallback -Dportable=true --buildtype=debugoptimized build
python3 "$PROJECT/scripts/rt/verify-baseline.py" "$PWD" "$baseline/pragtical-assistant"
meson compile -C build -j 3
SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy tini -s -- \
  ./scripts/run-local build test scripts/lua/tests
stage="$baseline/pragtical-stable-stage"
meson install -C build --no-rebuild --destdir "$stage"
cd "$baseline/pragtical-assistant"
mkdir -p "$stage/user/plugins/assistant"
git archive HEAD | tar -x -C "$stage/user/plugins/assistant"
"$PROJECT/scripts/rt/test-assistant.sh" "$stage/pragtical" "$PWD" "$baseline/assistant-logs"
```

공식 wrap URL에 접근할 수 없는 Cloud 환경에서는 환경 설치 과정이 채운
`/workspace/pragtical-rt/subprojects/packagecache/`에서 아카이브를 별도 복사한
뒤 실행한다. Meson과 `verify-baseline.py`가 원래 wrap의 SHA-256을 검사한다.
이 Python 검사는 두 upstream 체크아웃의 추적 파일 변경 여부도 확인한다.
LuaJIT의 `v2.1`과 linenoise의 `master`가 이동하면 검사가 실패한다. 이 경우
lock의 SHA를 기준으로 로컬 의존성을 다시 구성하고 upstream 패치가 그대로
적용되었는지 확인한다. 새 커밋을 조용히 받아들이지 않는다. `tini -s`는
PID 1이 종료된 고아 프로세스를 회수하지 않는 Cloud에서 종료 테스트를 유효하게
만든다. Assistant 실행기는 각 테스트 파일을 별도 프로세스에서 실행한다.
전체 디렉터리를 한 프로세스에서 실행할 때 이 환경에서 파일 디스크립터가
고갈됐다. 실제 AI 서버에 요청하는 `live_tests`는 별도 범위다.

## ARM32 Win32 smoke 빌드

Linux x86_64에서 Python 3, curl, tar/xz, sha256sum, zip/unzip을 설치한다.
`bootstrap-toolchain.sh`는 공식 LLVM-MinGW의 Linux x86_64용 MSVCRT 아카이브를
받아 release digest와 대조한다. Windows SDK나 Microsoft CRT DLL을 복사하지 않는다.
다음 명령을 이 포크 체크아웃 루트에서 실행한다.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
scripts/rt/build-smoke.sh "$toolchain"
unzip -t build-rt-smoke/pragtical-rt-win32-smoke.zip
```

ZIP에는 ARMv7-A Thumb-2 콘솔·GUI 프로브, PE 헤더·정적 import·unwind 리포트,
콘솔 디스어셈블리, 체크섬, 실기 절차와 라이선스가 들어 있다. CI도 같은
스크립트를 실행한다. [실기 테스트 절차](../../tests/rt/smoke/README.md)에 따라
Surface RT 1에서 실행하고 결과를 [STATUS.md](STATUS.md)에 기록한다.

## 편집기 ARM32 교차 빌드

`toolchains/windows-rt-armv7.ini`는 ARMv7/Thumb-2를 사용하고 Windows 6.3을
명시한다. Linux 용 `CFLAGS`, `CXXFLAGS`, `LDFLAGS`, pkg-config 검색 경로를
RT 구성에 전달하지 않는다. 아래 명령을 **별도의 안정 태그 체크아웃**에서
실행한다. 포크의 Lua 5.4 네트워크와 BitOp 호환 수정만 적용해 기준 소스와의 차이를
분리한다. Opus의 `rtcd=disabled`는 ARM Windows GNU 툴체인에서 사용할 수 없는
CPU 런타임 감지를 끈다. Opus 디코더는 포함된다.

```sh
git -C "$PROJECT" show --format= 7651d499c1252f216d8bd409fdadbeec4a407157 | git apply
export PATH="$toolchain/bin:$PATH"
meson setup build-rt --cross-file "$PROJECT/toolchains/windows-rt-armv7.ini" \
  --wrap-mode=forcefallback --buildtype=debugoptimized \
  -Dportable=true -Djit=false -Drenderer_backend=surface -Dnet=true -Dppm=false \
  -Dopus:rtcd=disabled
meson compile -C build-rt -j 3
for binary in build-rt/src/pragtical.exe build-rt/src/pragtical.com; do
  llvm-readobj --file-headers --coff-imports "$binary" > "$binary.pe.txt"
done
```

Windows SDK의 실제 RT 8.1 export와 실기 동작을 확인하기 전에는 PE 검사 결과와
실행 가능성을 별도로 판정한다. 아래 문서에서 확인한 항목을 추적한다.
[COMPATIBILITY.md](COMPATIBILITY.md)

## M2 오프라인 편집기 검사 ZIP

앞 절의 RT 빌드 디렉터리에서 네트워크 기능을 끄고 다시 컴파일한다.
기존 네트워크 후보 빌드를 보존하려면 별도 빌드 디렉터리를 사용한다.

```sh
meson configure build-rt -Dnet=false
meson compile -C build-rt -j 3
"$PROJECT/scripts/rt/package-editor-smoke.sh" "$toolchain" build-rt \
  "$PROJECT/build-rt-smoke/pragtical-rt-m2-editor-smoke.zip"
```

스크립트는 포터블 레이아웃, Lua 5.4, SDL surface, 두 ARMNT 실행 파일,
네트워크 런타임 제외 및 ZIP 무결성을 확인한다. 압축을 새 폴더에 푼 후
[RT 편집기 검사 절차](../../tests/rt/editor-smoke/README-RT.txt)를 실행한다.

## M3 오프라인 Assistant 검사 ZIP

위 M2 빌드와 [sources.lock.json](sources.lock.json)의 Assistant 체크아웃을
사용한다. 스크립트가 지정 커밋과 패치 체크섬을 확인하고, Assistant와 테스트 전용
공급자를 새 포터블 프로필에 배치한다.

```sh
"$PROJECT/scripts/rt/package-editor-smoke.sh" "$toolchain" build-rt \
  "$PROJECT/build-rt-smoke/pragtical-rt-m3-assistant-smoke.zip" \
  "$baseline/pragtical-assistant"
```

새 폴더에 압축을 풀고 [Assistant 실기 절차](../../tests/rt/assistant-smoke/README-ASSISTANT.txt)를
실행한다. Linux 호스트에서 같은 테스트를 할 때도 `-Dnet=false -Djit=false -Dppm=false`
포터블 빌드를 사용한다. 별도 설치 디렉터리에서 `stage-assistant-smoke.sh`를 실행하고
테스트 프로젝트 디렉터리를 작업 디렉터리로 하여 두 프로세스에서 세션 저장과 복원을
확인한다.

## M4 OpenAI 연결 검사 ZIP

검증 전용 안정 태그 체크아웃에 Lua 5.4 호환 커밋과 TLS 커밋 `f9f6bdf6`을
적용해 `-Dnet=true -Djit=false -Dppm=false`로 교차 빌드한다. 다운로드한 Debian
`ca-certificates` 아카이브는 서명된 인덱스와 [sources.lock.json](sources.lock.json)의
SHA-256에 맞아야 한다. 번들은 Mozilla 루트만 포함한다. 명시적인 CA가 필요한 경우
`PRAGTICAL_CA_BUNDLE`, `user/cacert.pem`, `data/cacert.pem`, Unix 시스템 경로
순서로 찾는다. 명시적으로 지정한 파일이 잘못되면 TLS 연결을 중단한다.

```sh
git -C "$PROJECT" show --format= f9f6bdf656634f86fff72393bd7150b690eb4cf1 | git apply
meson configure build-rt -Dnet=true
meson compile -C build-rt -j 3
"$PROJECT/scripts/rt/package-editor-smoke.sh" "$toolchain" build-rt \
  "$PROJECT/build-rt-smoke/pragtical-rt-m4-openai-probe.zip" \
  "$baseline/pragtical-assistant" "$ca_deb"
```

실기에서 [OpenAI HTTPS 검사 절차](../../tests/rt/openai-probe/README-OPENAI.txt)를
따른다. 먼저 키 없는 401 응답을 확인하고, 통과 후에만 짧은 API 대화를 시험한다.

## Assistant Lua 5.4 호환 검증

고정한 Assistant의 검증용 체크아웃에서 다음 패치를 적용한 뒤, 수정된
작업 파일을 별도 설치 프로필의 `user/plugins/assistant`에도 반영한다.
`git archive HEAD`는 작업 트리의 패치를 포함하지 않는다.

```sh
git apply --check "$PROJECT/patches/rt/assistant-lua54-unpack.patch"
git apply "$PROJECT/patches/rt/assistant-lua54-unpack.patch"
cp agent.lua "$stage/user/plugins/assistant/agent.lua"
cp mcp/init.lua "$stage/user/plugins/assistant/mcp/init.lua"
SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy tini -s -- "$stage/pragtical" test tests/mcp.lua
```

## M6 Cursor Cloud Agents 검증 ZIP

M5에서 검증한 네트워크·DPAPI 포함 ARM32 빌드, 고정 Assistant 소스 및 같은
CA 번들을 사용한다. 패키징 단계에서 Cursor Cloud v1 모듈과 Assistant 메뉴,
검증 스크립트를 넣는다.

```sh
PRAGTICAL_RT_STAGE_M6=1 "$PROJECT/scripts/rt/package-editor-smoke.sh" "$toolchain" build-rt \
  "$PROJECT/build-rt-smoke/pragtical-rt-m6-validation.zip" \
  "$baseline/pragtical-assistant" "$ca_deb"
```

[M6 실기 절차](../../tests/rt/m6-smoke/README-M6.txt)에서 원격 작업 및 재실행 후
복원을 한 보고서에 기록한다. 호스트 검증에는 네트워크를 켠 Lua 5.4 빌드와
고정 Assistant 설치본을 사용한다. 패키지의 `evidence/m6` 테스트와
`tests/rt/m6-smoke/ui-fixture.lua`를 각각 실행한다.

## M7 Codex ARM32 준비와 호스트 작업 검사

[sources.lock.json](sources.lock.json)의 Codex 소스와 Linux 배포본을 사용한다.
아래 호스트 검사는 임시 프로젝트와 루프백 모의 모델을 만든다. 실제 Codex
app-server가 파일을 읽고, 두 변경을 승인 과정 뒤 적용하고, 테스트 프로그램을
실행했는지 도구 출력과 디스크 내용으로 확인한다.

```sh
python3 tests/rt/m7-smoke/host_app_server.py /path/to/official/linux/codex
```

ARM32 런타임 검사에는 호스트용 Rust 1.99.1 설치 디렉터리와 `rust-src` 구성
요소가 필요하다. 스크립트는 설치본의 임시 복사본에서 Rust 표준 라이브러리를
다시 빌드하고, 시스템 RNG를 `BCryptGenRandom`으로 연결한다. 이후 기존
LLVM-MinGW와 C 시작 코드로 NT 6.3용 ARMNT 콘솔 프로그램을 만들고 PE 정적
import를 검사한다.

```sh
scripts/rt/build-m7-rust-smoke.sh "$toolchain" "$rust_toolchain" build-rt-smoke/m7
```

`m7-rust-smoke.exe`는 Rust 스레드, 난수 사용, 자식 프로세스와 stdout 파이프의
기반을 검사한다. M7 기능 합격은 실제 Surface RT에서 Codex app-server가
지정한 로컬 프로젝트의 소스를 읽고, 승인받은 변경을 적용하고, 프로젝트
테스트를 실행할 때 판정한다.

## M7 런타임과 M8 편집기 통합 검증 ZIP

M5 포터블 검증 ZIP, 위 M7 런타임 검사 디렉터리 및 Rust 1.99.1 배포본의
라이선스 파일을 사용한다. 배포 시 추가하는 M8 측정기도 ARM32로 교차 빌드하고,
실행 파일 네 개의 ARMNT/NT 6.3 헤더, ZIP 및 파일별 SHA-256을 검사한다.

```sh
scripts/rt/package-m7-m8-validation.sh "$toolchain" "$m5_zip" \
  build-rt-smoke/m7 "$rust_toolchain" \
  build-rt-smoke/pragtical-rt-m7-m8-validation.zip
```

새 폴더에 풀고 `Run-M7-M8-Validation.cmd`를 한 번 실행한다. Q는 짧은 검증,
F는 10회 재시작, 60초 유휴 상태 및 4시간 이상 반복 편집을 포함한다. 실행 결과는
`m7-m8-validation.txt`에 모인다. [실기 안내](../../tests/rt/m8-validation/README-M7-M8.txt)

## M9 Windows RT 8.1 릴리스 ZIP

검증한 M6 ZIP에서 실행 파일, 런타임, CA 인증서 및 라이선스를 가져온다. 기존
Assistant와 출시용 공급자 설정은 `data/plugins`에 배치하고, 사용자 설정은
`user`에서 관리한다. 스크립트는 ARMNT/NT 6.3 PE 헤더, 파일 체크섬을 확인하고
릴리스에 첨부할 ZIP과 `.sha256` 파일을 만든다.

```sh
scripts/rt/package-release.sh "$toolchain" "$m6_zip" rt-3.16.0.1 build-rt-release
```

릴리스 태그는 `BUILD-INFO.txt`의 소스 커밋을 가리킨다. [사용 안내 및 알려진 제한](RELEASE.md)
