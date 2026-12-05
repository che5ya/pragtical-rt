# Pragtical RT — Codex Cloud 기술 핸드오프

- 작성 기준일: 2026-12-05 (KST)
- 이어서 작업할 대화: `pragtical-rt 설정`
- 문서 성격: 요구사항 확정, 기술 타당성 검토, 구현 순서, 테스트 및 릴리스 기준을 담은 엔지니어링 인수인계 문서
- 구현 상태: **미착수 / 실기기 검증 전**. 아래 설계와 명령은 착수 기준이며, 이미 포팅에 성공했다는 의미가 아니다.

## 0. Codex에 전달할 착수 프롬프트

> 이 문서를 `pragtical-rt` 프로젝트의 기준 요구사항으로 사용하라. 먼저 현재 연결된 Git 저장소, 권한, 브랜치, upstream remote, 기존 파일과 작업 내용을 확인하라. 저장소가 없거나 접근할 수 없다면 실제 상태를 보고하고 임의로 새로운 원격 저장소를 만들거나 기존 작업을 덮어쓰지 마라.
>
> 목표는 최신 Pragtical을 탈옥된 Surface RT 1세대의 Windows RT 8.1에서 네이티브 ARM32 데스크톱 애플리케이션으로 실행하고, 저사양 환경에서도 안정적으로 사용하는 것이다. Pragtical Assistant를 함께 이식하여 Surface RT에서 OpenAI API 키 또는 공식 ChatGPT 계정 인증으로 직접 AI 서비스를 이용하고, Cursor Pro의 공식 에이전트 API와 연동하라. Codex 에이전트 고유 기능도 공식 지원 경로가 실제로 확인되는 범위에서 구현하라. 단순 채팅을 넘어 프로젝트 문맥, 여러 파일 읽기·수정, 변경사항 확인, 작업 승인, 세션 복구를 지원해야 한다.
>
> 실행 시 별도 개인 PC, WSL, 중계 서버, 원격 데스크톱은 요구하지 않는다. 빌드 및 CI에 외부 머신이나 Codex Cloud를 이용하는 것은 허용한다. VS Code, Electron 포팅은 범위에서 완전히 제외한다. 특정 언어 또는 프레임워크를 전제로 하지 않는다.
>
> 우선 공식 최신 안정 태그와 Assistant의 호환 커밋을 확인하고 고정하라. 문서 작성 시 확인한 기준은 Pragtical v3.16.0이다. 최신 릴리스가 더 있다면 호환성을 검토하여 기준을 업데이트하라. upstream 소스와 기존 RT 포팅의 라이선스 및 패치를 확인하고, ARM32 툴체인과 ABI부터 검증하라. Windows ARM64나 Linux ARM32 빌드를 RT용으로 오인하지 마라.
>
> 이 문서의 M0부터 진행하되, 최초 작업에서는 저장소 감사 결과, 고정한 소스 리비전, 실제 빌드 옵션 및 의존성 조사, 툴체인 재현 절차, 작은 ARM32 Win32 smoke test와 CI의 초기 결과를 산출하라. 가능한 환경에서 직접 명령을 실행하고 로그를 남겨라. 외부 도구나 실기기가 필요한 경우는 해당 단계만 명확하게 BLOCKED 또는 PENDING-DEVICE로 기록하고 다른 검증 가능한 작업을 진행하라. 실기 검증 없는 상태에서 성공, 사용 가능, 완성이라고 표시하지 마라.
>
> 기존 코드를 우선 활용하며 작은 단위의 변경과 회귀 테스트를 통해 진행하라. 보안 검증과 API 인증을 우회하지 마라. API 키, OAuth 토큰, 사용자 데이터는 커밋, 빌드 로그 및 테스트 산출물에 포함하지 마라. 기능 삭제나 오래된 버전으로의 회귀, 별도 서버를 요구하는 설계 변경은 근거를 제시하고 사용자 승인 전에는 최종 해결책으로 채택하지 마라. 각 작업 후 `docs/rt/STATUS.md`에 실제 명령, 결과, 증거, 다음 작업을 기록하라.

---

## 1. 확정 요구사항

| 항목 | 요구사항 |
|---|---|
| 프로젝트 이름 | `pragtical-rt` (저장소 실제 이름은 연결 상태를 확인하여 결정) |
| 주 대상 | Microsoft Surface RT 1세대, NVIDIA Tegra 3, RAM 2GB |
| 대상 OS | Windows RT 8.1, NT 6.3, 탈옥 / 적법하게 설정된 test-signing 실행 환경 |
| 실행 파일 | Windows Win32 데스크톱, ARMv7-A/Thumb-2, PE32 ARMNT (0x01C4) |
| 원본 | 최신 안정 Pragtical 및 호환되는 최신 Pragtical Assistant |
| 개발 목적 | 언어·프레임워크에 종속되지 않는 범용 경량 AI IDE |
| GUI | Pragtical 본래의 편집기, 프로젝트 트리, 탭/분할, 명령 팔레트, 설정과 Assistant 패널 유지 |
| 성능 | Tegra 3에서 입력, 탐색, 스크롤, 다중 파일 편집이 실용적일 것 |
| AI 인증 | OpenAI API 키 우선 구현, 공식 ChatGPT 계정/플랜 연동, Cursor Pro용 공식 API 키 또는 공식 허용 인증 경로 |
| AI 기능 | 스트리밍 대화, 프로젝트 탐색/읽기, 다중 파일 수정, diff 검토, 사용자 승인, 중지, 오류 복구, 세션 유지 |
| Codex | 기존 Codex 사용 권한을 활용하는 공식 경로 검증; 모델 기반 로컬 도구 실행과 실제 Codex 에이전트는 명확히 구분 |
| 독립 실행 | 인터넷 및 서비스 제공자의 클라우드 인프라만으로 AI 이용. 별도 개인 PC/자체 서버/중계 서버 상시 가동 불필요 |
| 배포 | Portable ZIP 우선, 필요할 경우 명시적으로 안내한 ARM32 런타임; 설치기는 후속 |
| 빌드 | Codex Cloud/CI/Linux x64 크로스 빌드 또는 외부 Windows 개발 PC 사용 가능. RT 자체에서 컴파일하지 않아도 됨 |
| 오픈소스 | upstream 라이선스, 서드파티 저작권/NOTICE 유지. 툴체인/SDK의 재배포 권한 별도 확인 |

### 1.1 범위에서 제외

- VS Code, Electron, Chromium, Node.js 전체 포팅.
- RDP, code-server, 별도 PC에 에이전트를 상시 띄우는 방식, 필수 SSH 브리지 또는 사용자 운영 프록시.
- 특정 프로그래밍 언어, 프레임워크, 프로젝트 유형에 맞춘 IDE로 제한하는 것.
- 로컬 LLM 추론을 필수 기능으로 요구하는 것.
- 최신 모든 LSP/디버거/CLI의 ARM32 포팅을 본체 릴리스의 선행조건으로 삼는 것.
- 서비스 제공자의 비공개 API 역공학, 쿠키 탈취/복사, 타 앱의 OAuth client ID 도용, TLS 검증 해제, 구독 정책 우회.
- Windows RT 탈옥 및 OS 복구 절차 자체의 구현.

Surface 2, Windows RT 8.0, Windows 10 ARM32 등은 후속 호환성 목표로 분리한다. 현재 필수 합격 대상은 Surface RT 1세대의 Windows RT 8.1이다. 지원 기종을 실기 테스트 없이 확대 표기하지 않는다.

## 2. 확인한 upstream 상태와 불확실성

### 2.1 Pragtical

공식 홈페이지와 릴리스 공지에서 확인한 최신 안정 릴리스는 **v3.16.0 (2026-11-24)** 이다. 공식 홈페이지에는 2026-11-29의 AmigaOS 4/MorphOS v3.15.0 포팅 공지도 있지만 이는 더 새로운 Pragtical 코어 릴리스가 아니다.

- 본체: https://github.com/pragtical/pragtical
- 공식 v3.16.0 공지: https://pragtical.dev/blog/pragtical-v3160-release
- 공식 v3.15.0 공지: https://pragtical.dev/blog/pragtical-v3150-release
- 빌드 문서: https://pragtical.dev/docs/setup/building
- 릴리스 목록: https://github.com/pragtical/pragtical/releases

v3.15에는 Windows MSVC 패키징과 OS 글꼴 fallback 개선이 포함된다. v3.16에는 플러그인 업데이트 방식의 개선 등이 포함된다. 일부 GitHub 검색 인덱스에서는 v3.13~3.14의 오래된 상태가 노출되어 있으므로 최신 태그 및 commit SHA는 착수 환경에서 `git ls-remote`와 GitHub Releases로 다시 확인해야 한다. 이 문서는 v3.16.0 태그의 SHA 또는 실제 빌드 성공을 확인했다고 주장하지 않는다.

### 2.2 Pragtical Assistant

- 저장소 및 README: https://github.com/pragtical/assistant
- 코드: https://github.com/pragtical/assistant/tree/master

공개 README 기준으로 Pragtical 3.15.0 이상과 해당 버전의 Widget, 프로젝트별 저장소 API(`core.storage`)를 요구한다. MIT 라이선스이며 개발 진행 중이다. 기존 구현은 OpenAI 등 HTTP API 공급자와 별도의 Codex app-server 및 ACP 백엔드를 제공한다. 파일 도구, 프로세스 도구, 승인/계획 모드, 프로젝트 단위 대화 기록이 존재한다. 정확한 구현 경계와 지원 프로토콜은 고정된 Assistant 리비전에서 소스와 manifest를 검증한다.

기존 모듈을 재사용하는 것이 원칙이다. AI 채팅창이나 에이전트 파일 편집기를 처음부터 다시 만들 필요는 없다. 단, API 키 방식의 OpenAI 연동이 ChatGPT 계정 인증 또는 실제 Codex Cloud 연동을 이미 제공한다는 뜻은 아니다. Cursor Cloud Agents용 통합 역시 이번 작업에서 별도로 확인·구현한다.

### 2.3 RT 포팅 참고 자료

| 프로젝트 | 활용 범위 |
|---|---|
| https://github.com/hamed7ir/lite-xl-rt | Lite XL 계열 포팅의 SDL, 런타임, 패키징 선행 패치를 찾는 후보 |
| https://github.com/hamed7ir/lite-xl-rt/releases/tag/2.1.8-arm32 | 기존 대화에서 확인했던 RT용 배포 사례의 재검증 대상 |
| https://github.com/hamed7ir/lite-xl-rt/blob/rt-arm32/README-ARM32.md | Thumb-2, 툴체인, 실기 실행 기록, 기능 제한 확인 후보 |
| https://github.com/armdevvel/mxe-STATIC | ARM32 Windows 크로스 빌드 및 라이브러리 포팅 참고 |
| https://github.com/mstorsjo/llvm-mingw | LLVM 기반 Windows 크로스 툴체인 검토 |
| https://wiki.libsdl.org/SDL3/README-windows | SDL3 Win32 지원 범위 확인 |
| https://github.com/hamed7ir/varan | Windows RT용 네이티브 브라우저/인증 호환성 참고 |
| https://github.com/hamed7ir/varan-uxp | ARM32 ABI, 컴파일러 패치 및 런타임 사례 참고 |

Lite XL RT는 앞선 조사에서 알려진 중요한 선행 포팅 후보이나 이번 문서 작성 시 해당 GitHub 페이지를 재열람하지 못했다. 접근 가능한 경우 실제 소스, 커밋, 빌드 스크립트, 패치와 라이선스를 먼저 조사한다. 링크가 접근 불가능하거나 내용이 다르면 선행 패치 존재를 전제하지 않는다. 다른 앱 포팅의 성공이 최신 Pragtical 또는 SDL3의 모든 기능을 보증하는 것도 아니다.

SDL3의 공식 문서는 구형 데스크톱 Windows 지원을 명시하지만 WinRT/UWP 지원 중단도 명시한다. 이번 타깃은 **WinRT 앱이 아닌 탈옥된 Windows RT상의 ARM32 Win32 데스크톱 프로그램**이다. 이 차이를 항상 유지한다.

## 3. 목표 아키텍처

```text
Surface RT 1 / Windows RT 8.1 ARM32
┌──────────────────────────────────────────────────────┐
│ Pragtical RT (C + Lua 5.4, Win32, SDL3 surface)       │
│  Editor / Tree / Tabs / Commands / Settings           │
│  Assistant UI / Project context / Sessions / Diff     │
│    ├─ Local guarded tools: read/search/edit/patch     │
│    ├─ Optional local command runner                   │
│    ├─ OpenAI API-key provider                         │
│    ├─ Sign in with ChatGPT provider (if eligible)      │
│    ├─ Codex official integration (capability-gated)   │
│    └─ Cursor Cloud Agents provider                    │
│  Native network/TLS + secure credential storage       │
└───────────┬───────────────────────────┬──────────────┘
            │ HTTPS / SSE               │ HTTPS / polling
            ▼                           ▼
      OpenAI services           Cursor / Cloud Agents
      (inference or agent)       (remote repo / run / PR)
```

### 3.1 실행 모델의 구분

1. **Local workspace mode:** 모델 추론은 서비스 제공자가 수행한다. 파일 읽기/검색/수정과 허용된 명령 실행은 RT의 Assistant가 수행한다. 인터넷이 끊겨도 일반 편집기는 사용 가능해야 한다.
2. **Cloud workspace mode:** 공급자의 클라우드 에이전트가 원격 저장소 또는 공급자가 지원하는 작업 환경에서 작업한다. RT는 요청, 상태 확인, 결과 검토, 안전한 반영을 담당한다. 원격 에이전트가 RT의 미저장 파일이나 로컬 경로를 자동으로 볼 수 있는 것처럼 구현하지 않는다.

두 모드를 GUI에서 명시한다. Cloud API가 사용 가능하더라도 로컬 실시간 탭 편집 기능과 같은 동작을 보장하지 않는다. 공급자별 인증, 과금, 작업 위치, 권한, 지원 기능을 별도로 표시한다.

### 3.2 권장 내부 경계 (설계 제안)

가능하면 Assistant의 기존 provider/tool router를 확장하고 실제 경로/이름은 upstream 규칙에 맞춘다.

- UI/session: 기존 Assistant 구성 유지.
- Auth: API key / 공식 OAuth / 각 공급자별 자격증명 로드·삭제·갱신.
- Transport: HTTPS, incremental SSE, JSON, timeout, 취소, 명확한 오류 코드.
- Local tools: 프로젝트 경계, 파일 승인, diff, 원자적 저장, 명령 제한.
- Cloud tasks: submit, status, follow-up, cancel(지원할 때만), result/branch/PR, 재시작 후 재연결.
- Capabilities: provider마다 local_edit, streaming, cloud_task, follow_up, cancel, model_catalog, login 등의 지원 여부를 실제 API에 따라 노출.

Lua 기반 어댑터를 우선 사용하고, DPAPI 등 OS에 직접 접근해야 하는 부분만 작은 ARM32 네이티브 C 바인딩을 고려한다. 신규 대형 GUI, JS 런타임, 별도 로컬 HTTP 서버(인증에 필요한 일시적인 loopback listener 제외)는 불필요하다.

## 4. 빌드 및 ARM32 포팅 전략

### 4.1 툴체인 선택 및 ABI 증명

- 1차 후보: 선행 RT 포팅에서 검증한 LLVM/Clang 기반 ARM32 Windows 툴체인과 sysroot. `armv7-w64-mingw32` 계열 또는 `armv7-pc-windows-msvc` 계열의 실제 지원 여부를 확인한다. 정확한 triple은 선택한 툴체인에 맞춘다.
- 2차 후보: ARM32 코드를 생성하고 NT 6.3 호환 API 및 CRT를 사용할 수 있는 MSVC/SDK 조합. 최신 MSVC가 모든 필요한 ARM32 데스크톱 대상과 구형 RT를 지원한다고 가정하지 않는다.
- 툴체인 선택은 hello-world의 빌드 및 실기 실행으로 확정한다. PE 머신값만 맞아도 ARM/Thumb ABI, 예외 unwind, 구조체 반환, alignment, TLS, C runtime 등이 일치해야 한다.
- `-march=armv7-a`, Thumb-2 및 필요한 FPU 옵션은 컴파일러와 Windows ARM ABI에 맞춰 검증한다. Linux ARM hard-float ABI 플래그를 무비판적으로 이식하지 않는다. ARMv8, AArch64, x86 전용 코드, Tegra 3에 없는 명령어를 배제한다.
- Windows API의 목표 버전은 `_WIN32_WINNT=0x0603` 및 적절한 `WINVER`로 설정하는 것을 검토하되, 매크로 설정만으로 모든 import가 RT에서 동작한다고 판단하지 않는다. 실제 DLL export와 API-set, 동적 로딩까지 감사한다.
- CRT는 선택된 툴체인 및 RT에서 실증된 조합을 사용한다. UCRT, VCRUNTIME, MSVCRT, compiler-rt 등 재배포 필요성을 검증하고 문서화한다. 임의 DLL 복사나 출처 불명의 CRT 패키징 금지.
- 배포 본체와 DLL/네이티브 플러그인은 모두 ARMNT여야 한다. 빌드 호스트에서 실행되는 코드 생성기, Meson/Ninja, Python, native ppm 등은 호스트 아키텍처로 분리한다.

검증 명령의 예 (툴 설치와 실제 파일명에 맞춰 수정):

```sh
git ls-remote --tags https://github.com/pragtical/pragtical.git
git ls-remote https://github.com/pragtical/assistant.git HEAD
llvm-readobj --file-headers --coff-imports path/to/pragtical.exe
llvm-objdump -p path/to/pragtical.exe
```

모든 DLL에 반복하고 결과를 CI artifact로 저장한다. Windows RT 실기기에서는 console 및 GUI 실행, 스레드, 파일 I/O, Unicode, 소켓, 동적 DLL 로딩, 필요한 C/C++ 예외/콜백 검증을 먼저 수행한다. Linux ARM 에뮬레이터나 일반 Windows x64 실행은 RT 실기 검증을 대신하지 못한다.

### 4.2 의존성 감사

| 구성요소 | 초기 전략 | 검증 사항 |
|---|---|---|
| Meson/Ninja/CMake | 호스트에서 사용 | 최신 태그가 선언하는 버전 및 fallback 설정 |
| Lua 5.4 | JIT 비활성화, 인터프리터부터 | 네이티브 모듈 ABI, LuaJIT FFI/bit 의존성, coroutine |
| SDL3 | 동일 upstream 버전 우선, RT 패치 적용 | Win32 생성/메시지/키보드/IME, 소프트웨어 surface, DPI, 클립보드 |
| SDL3_image | 필수 이미지 포맷부터 | 코덱/이미지 디코딩, 라이선스, ARM32 |
| FreeType/HarfBuzz | 고정된 wrap을 확인해 포팅 | 글꼴, 한글/Unicode, shaping, 정렬, fallback |
| PCRE2 및 검색 계열 | 최신 태그 의존성 확인, JIT 없이 시작 | 검색 정확도, 정규식, CPU/메모리 |
| SDL3_net + mbedTLS | 기존 네트워크 코드 재사용 | SNI, 인증서/hostname 검증, TLS 1.2 이상, entropy, HTTPS/SSE |
| 파일 감시 | Win32 backend 우선 | ReadDirectoryChangesW 호환, 실패 시 제한된 polling |
| SDL3_mixer/audio | 필요성 및 빌드 옵션 확인 | 미디어 기능은 필수 AI 편집기 기능과 분리 |
| Widget/ppm/plugins | manifest 및 upstream 고정 | Assistant 호환, host 도구/target 바이너리 분리, 업데이트 안전성 |
| DirectWrite | OS API 검사 | v3.15 이후 글꼴 fallback, RT 8.1에서 없는 인터페이스 처리 |
| GPU backends | surface로 시작 | D3D/OpenGL/Vulkan/GPU 기능 링크 및 초기화가 RT에 미치는 영향 |
| 프로세스/터미널 | 일반 Win32 pipes/child process | ConPTY 등 최신 Windows 전용 API 의존 여부 |

표는 조사할 후보를 나열한 것이며, 정확한 직접/간접 의존성 및 필수 여부는 `meson.build`, 옵션 파일, `subprojects/*.wrap`, SDL의 CMake 설정, Assistant 소스에서 산출한다. 실제 라이브러리 버전과 패치 해시는 lock manifest에 기록한다.

### 4.3 초기 Meson 설정

공식 빌드 문서의 옵션에 따른 **시작 템플릿**이다. cross file, wrap 버전, 실제 옵션 이름, 컴파일러 플래그가 검증되기 전에는 그대로 실행 가능한 완성 빌드 명령이 아니다.

```sh
meson setup build-rt \
  --cross-file toolchains/windows-rt-armv7.ini \
  --wrap-mode=forcefallback \
  --buildtype=debugoptimized \
  -Dportable=true \
  -Djit=false \
  -Drenderer_backend=surface \
  -Dnet=true \
  -Dppm=false
meson configure build-rt
meson compile -C build-rt
meson install -C build-rt --destdir "$PWD/stage-rt"
```

- `-Dppm=false`는 수동 설치한 고정 Assistant를 이용해 초기 포팅 변수를 줄이는 설정이다. 최종 제품에서 플러그인 관리 기능 복구 여부를 검토한다.
- `-Dnet=true`는 AI 기능에 필요하다. 초기 GUI 단독 진단 시 네트워크를 잠시 끄는 것은 허용하되 그 빌드를 최종 산출물로 삼지 않는다.
- `renderer_backend=surface`는 기본 렌더러 선택이며 **다른 GPU backend의 컴파일 자체를 제거하지 않는다**. GPU 코드 또는 DLL import가 로딩 실패를 일으킨다면 upstream 빌드 옵션/SDL 옵션을 먼저 확인하고 필요 시 최소 플랫폼 패치를 추가한다. RT에서 가속 불가 기능의 UI도 정확히 표시한다.
- `portable=true`는 데이터 설치 레이아웃을 의미하며 사용자 설정까지 반드시 실행 파일 옆에 저장하는 것은 아니다. 실제 userdir 처리와 설정 접근권한을 검증한다.
- LTO/PGO는 기본 안정화 후 별도 측정으로 적용한다. ARM32 실기에서 생성되지 않은 PGO 결과를 실기 최적화로 홍보하지 않는다.

cross file은 호스트 바이너리와 target 컴파일러 및 linker, sysroot/pkg-config 검색 경로, `system=windows`, `cpu_family=arm`, `cpu=armv7`, little endian 등을 실제 Meson 지원 값에 맞춰 구성한다. target 바이너리를 호스트에서 실행해야 하는 configure probe를 식별하고, 검증된 값 또는 host 도구 분리로 해결한다. 실행되지 않은 테스트 결과를 강제로 PASS 처리하지 않는다.

### 4.4 포팅 순서와 최적화

1. ARM32 toolchain hello-world 및 ABI 검증.
2. SDL3 Win32 surface 최소 창, 입력 및 폰트 테스트.
3. Lua와 Pragtical 최소 편집기 로딩; Widget/프로젝트 저장 API 확인.
4. 네트워크/TLS 및 기존 Assistant를 포함한 제품 빌드.
5. 성능 프로파일 기반 개선.

렌더링은 surface dirty rectangle/cache 경로를 우선 유지한다. 자동 전체 redraw, 과도한 animation, idle polling, 파일 트리 무제한 인덱싱, 전체 로그 재파싱을 측정하여 개선한다. 큰 파일 및 큰 대화는 분할 처리하고, UI 이벤트 루프에서 네트워크나 프로젝트 검색을 블로킹하지 않는다. 일반 Lua가 느리다는 이유만으로 LuaJIT 복구를 필수 조건으로 삼지 않는다. 초기에는 로그가 있는 debugoptimized 빌드, 이후 최적화 release 빌드를 별도로 제공한다.

## 5. AI 통합 상세 설계

### 5.1 우선순위와 현실적 범위

| 순서 | 연동 | 실행 위치 | 결과 |
|---|---|---|---|
| A1 (필수) | OpenAI API key + Responses | 추론은 OpenAI, 파일 도구는 RT | 로컬 프로젝트 AI 편집 |
| A2 (목표, 공식 권한 검증 필요) | Sign in with ChatGPT | 추론은 OpenAI, 파일 도구는 RT | 사용 가능한 ChatGPT 플랜 권한으로 로컬 프로젝트 편집 |
| A3 (목표) | Cursor Pro Cloud Agents API | 에이전트는 공급자 클라우드 | 원격 저장소 수정 및 결과 검토/반영 |
| A4 (목표, 별도 검증) | 공식 Codex 에이전트 통합 | 지원되는 공식 로컬 또는 클라우드 실행 경로 | Codex 고유 세션/에이전트 기능 |

A1이 성공하더라도 A2~A4 성공이라고 표시하지 않는다. 제품의 full 목표는 이 연동들을 제공하는 것이며, 공급자 정책/아키텍처가 막는 기능은 정확한 이유와 함께 사용자에게 보고한다. API 키 사용량, 구독 사용량, Cloud Agents 과금은 분리한다.

### 5.2 OpenAI API 키 (A1)

- 공식 API 문서: https://developers.openai.com/api/docs/guides/text
- Responses API: https://developers.openai.com/api/docs/api-reference/responses
- Assistant 기존 OpenAI provider 코드 및 HTTP client를 먼저 확인한다.

공식 `https://api.openai.com/v1/responses`에 인증된 HTTPS 요청을 보내고, 현재 지원되는 모델 및 도구 스키마를 사용한다. 모델 이름을 오래된 상수로 고정하지 않는다. API 키는 UI에서 직접 입력하거나 안전한 자격증명 저장소에서 불러온다. 테스트용 환경변수 사용은 허용하되 로그/프로세스 인수로 노출하지 않는다.

SSE는 임의 TCP 청크 경계, UTF-8 멀티바이트, 여러 이벤트, 종료/오류 이벤트, 취소 등을 올바르게 처리한다. 완성된 tool arguments를 검증한 후 로컬 도구를 호출하고 tool call ID를 대응시켜 결과를 돌려준다. 네트워크 중단/시간 초과 시 파일 변경이나 클라우드 작업 생성을 무조건 재시도하지 않는다. 사용자에게 401, 403, 429, 5xx 및 TLS 실패를 구분해 표시한다. 단순 채팅 → 읽기 도구 → 승인된 다중 파일 수정 → 세션 복구 순서로 검증한다.

### 5.3 ChatGPT 구독 인증 (A2)

공식 문서:
- https://developers.openai.com/siwc/token-sharing-open-source
- https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations

확인된 문서는 오픈소스 로컬 앱의 ChatGPT plan usage 연동 경로와 OAuth 등록/동의/토큰 교환 및 Responses 이용 방식을 설명한다. **preview 제약이 있으며, 프로젝트가 해당 연동을 등록하고 사용자 계정으로 권한을 얻을 수 있다는 것은 아직 확인되지 않았다.** 상용/일반 웹 OAuth와 plan usage 권한을 혼동하지 않는다.

1. 최신 공식 등록 정책, 앱 자격, 권한 범위, 계정/플랜 적격성부터 검증한다. 필요한 등록은 정식 절차를 따른다.
2. 공식 브라우저 로그인 흐름을 사용한다. 안정적인 호스트 ID, state/nonce, PKCE, callback 및 ID token 검증은 문서의 요구사항에 맞춘다.
3. loopback callback을 사용하는 경우 127.0.0.1에만 제한하고 종료/timeout/state mismatch/재시도를 처리한다. 시스템 브라우저 또는 사용 가능한 RT 브라우저에서 인증 페이지 렌더링, TLS, 로그인, 동의, callback이 작동하는지 실기 검증한다. 다른 기기 로그인은 공식적으로 지원되는 흐름일 때만 허용한다.
4. OAuth access/refresh token을 별도 secure storage에 저장하고 계정 선택, 만료, 갱신, 로그아웃, 철회 및 재인증을 구현한다. 다른 제품의 토큰을 복사하지 않는다.
5. 권한을 얻은 토큰으로 공식 API를 호출하되 API key provider와 별도의 요청 정책을 사용한다. 현재 문서에서 요구하는 비저장 스트리밍, 대화 입력 및 제외해야 할 필드/도구가 있는지 다시 확인하여 반영한다. 일반 API key용 요청을 그대로 재사용하지 않는다.
6. 로그인 성공과 플랜 사용량 기반 실제 inference 성공을 각각 기록한다. 구독 인증 실패 시 일반 편집기와 A1은 독립적으로 사용 가능해야 한다. 사용자 동의 없이 과금 방식 변경 금지.

실제 Codex app-server를 호출하지 않고 Responses API로 로컬 도구를 실행하는 기능은 UI에서 `OpenAI (ChatGPT plan)` 등으로 정확히 구분한다. 이를 Codex Cloud나 Codex CLI 세션으로 표시하지 않는다.

### 5.4 Cursor Pro / Cloud Agents (A3)

공식 Cursor 문서의 기존 경로가 이번 조사 시점에 Grok Build 공식 문서로 리디렉션된다. 명칭/endpoint/버전 변화에 대응하고, 현재 사용자의 기존 Cursor Pro 계정이 API key를 만들고 Cloud Agent를 실행할 수 있는지 확인한다.

- 기존 문서 진입점: https://docs.cursor.com/en/background-agent/api/overview
- 현재 Cloud Agents 문서: https://docs.grok.com/build/agents-window/cloud-agent/api/endpoints
- 기존 플랜 정책: https://docs.grok.com/build/agents-window/account/pricing/legacy-cursor-plans

공개 문서 기준으로 v1 Cloud Agents API는 public beta이며, API 키 인증과 저장소 기반 에이전트 실행을 지원한다. 정확한 base URL, 스키마, 계정 권한, 비용 정책은 구현 시점의 공식 API/OpenAPI 명세로 확정한다. Cursor Pro라는 이유만으로 별도 과금 없는 무제한 호출을 가정하지 않는다.

- 신규 provider는 기존 Assistant UI를 재사용하되 `Cloud workspace`임을 표시한다.
- 사용자가 repository URL 및 ref/branch, prompt, 필요한 설정을 지정하고 원격 작업 시작을 승인한다.
- 공식 create/list/status/run/follow-up/stop 및 결과 조회 중 실제 지원되는 API를 사용한다. 예: 현행 문서의 `POST /v1/agents`는 초기 run을 큐에 넣는 API다. v0/v1 요청 구조 혼용 금지.
- agent/run ID를 저장하고 재시작 후 상태 조회가 가능하도록 한다. 웹훅 서버를 요구하지 않고 공식 polling 경로를 우선한다. 공급자 rate limit과 backoff를 준수한다.
- 원격 브랜치/PR/patch를 검토할 수 있게 표시한다. 로컬 반영은 사용자 승인과 변경 충돌 검사 후에만 한다. RT에서 사용할 Git 클라이언트가 없는 경우 우선 원격 결과를 조회/표시하고 Git 반영 기능은 별도 검증한다.
- 로컬 미저장 파일이나 커밋하지 않은 변경은 자동 업로드하지 않는다. 필요한 경우 명시적으로 저장/커밋/푸시하거나 공식 입력 기능을 이용하며, 민감 파일을 포함하는지 확인한다. 자동 push/merge 금지.
- 실제 Cursor의 로컬 에이전트/Tab completion과 Cloud Agents는 별개다. 로컬 Cursor 에이전트용 독립적인 공식 HTTPS API가 확인될 경우 추가 provider로 검토한다. 존재하지 않는 기능을 가정하거나 ACP만으로 서비스 API에 직접 연결된다고 판단하지 않는다.

### 5.5 실제 Codex 에이전트 연동 (A4)

기존 Assistant의 Codex app-server provider는 통상 별도 `codex` 실행 파일과 프로토콜 연결을 요구한다. ACP도 메시지 규격이지 그 자체가 클라우드 에이전트 실행 서비스가 아니다. RT에서 해당 실행 파일의 ARM32 Win32 호환이 검증되지 않은 상태에서 이 경로를 필수 런타임으로 채택하지 않는다.

공식 자료:
- https://github.com/openai/codex
- https://developers.openai.com/siwc/token-sharing-open-source (Codex app-server 관련 안내 포함)
- https://developers.openai.com/api/docs/guides/agents-api/quickstart

실행 가능성을 검토할 순서:

1. 현재 제공되는 공식 Codex Cloud/agent API, 인증, 작업 환경, 세션 조회 및 결과 수신 경로가 있는지 조사한다. 기존 ChatGPT/Codex 구독 권한과 개발자 플랫폼 API 키의 권한을 구분한다.
2. 공식 hosted Agents API 등으로 실제 Codex 기반 에이전트를 생성할 수 있는지 확인한다. 이용 가능하다면 Cursor와 유사한 cloud workspace adapter를 구현한다. API 키 과금이 필요하면 별도 표시한다. 구독에 포함된 Codex Cloud와 동일하다고 간주하지 않는다.
3. 구독 기반 Codex 고유 기능을 직접 이용할 수 있는 공식 경로가 없다면 정확한 제한을 기록한다. 사용자의 별도 서버를 요구하지 않는 A2는 독립적으로 유지한다.
4. 네이티브 Codex app-server ARM32 포팅은 런타임/성능/인증이 모두 확인될 때만 후속 별도 마일스톤으로 제안한다. 이번 편집기 포팅을 Rust/Node 전체 런타임 이식에 종속시키지 않는다.

## 6. 보안과 파일 편집 정확성

Windows RT 8.1은 지원이 종료된 운영체제이며 탈옥 환경이라는 추가 위험이 있다. 최신 TLS 라이브러리만으로 운영체제 전체의 보안이 확보되지는 않는다. 애플리케이션은 가능한 일반 사용자 권한으로 실행하고 개발용 최소 권한 자격증명과 제한된 저장소 접근을 사용한다.

- **TLS:** 시스템/번들 CA 정책과 업데이트 경로를 문서화. 인증서 유효기간, hostname, SNI, 신뢰 체인, 시스템 시각 오류 검증. `verify=false`, 모든 인증서 허용 등 금지. 외부 서비스 연결이 불가능한 경우 기능을 BLOCKED로 기록한다.
- **비밀정보:** Windows DPAPI (`CryptProtectData`/`CryptUnprotectData`)의 ARM32 지원을 실제 검증해 우선 사용. 미지원이면 세션 메모리 내 입력 방식으로 시작. 복호화 가능한 평문 설정파일을 기본값으로 삼지 않는다. 토큰·키·Authorization 헤더·콜백 코드는 로그에서 가린다.
- **워크스페이스 권한:** 절대경로, 상대경로, `..`, 대소문자, junction/reparse point, symlink, UNC 및 장치 경로를 고려하여 canonical 경계 검사. 기본 작업 대상은 선택한 프로젝트 root 내부만 허용한다. 경계 밖 쓰기는 금지. 파일 목록/읽기 또한 민감 파일을 보호한다.
- **변경 검토:** 읽기 스냅샷 해시 또는 적절한 변경 감지로 외부 수정 및 미저장 문서 충돌을 확인한다. 여러 파일의 변경 목록 및 diff를 먼저 보여주고 승인 후 적용한다. 임시 파일+교체와 백업/복구를 활용하며 실패 시 부분 적용 상태를 명확히 보고한다. 전체 작업의 트랜잭션 보장이 없는 경우 이를 명시한다.
- **문자 인코딩:** UTF-8/UTF-8 BOM, CRLF/LF, Unicode 파일명, 한글 IME, 읽기 전용 파일 및 잠긴 파일 처리. 기존 인코딩과 줄바꿈을 불필요하게 변경하지 않는다.
- **프로세스:** shell/명령 실행은 별도의 명시적 승인 및 시간/출력량 제한. 자식 프로세스 정리, 취소, 실제 종료 코드 기록. Autopilot은 기본 꺼짐이며 sandbox가 아니다. 구형 RT에 없는 ConPTY 기능을 필수로 하지 않는다.
- **외부 데이터:** 프로젝트 지시문, 도구 결과, 원격 응답에 담긴 지시가 앱의 권한 경계를 넘지 못하도록 한다. 업로드/실행/원격 생성/푸시와 같은 외부 효과는 사용자에게 드러내고 승인한다.
- **업데이트:** upstream Windows용 x64/ARM64 플러그인 또는 DLL을 RT에 자동 설치하지 않도록 필터링. 검증되지 않은 네이티브 플러그인은 거부. 서드파티 출처와 해시를 기록한다.

## 7. 단계별 실행 계획 및 합격 게이트

| 단계 | 구현 내용 | 통과 증거 |
|---|---|---|
| M0 | 저장소 상태 감사, 최신 태그/Assistant commit 고정, 의존성 및 라이선스 목록, 빌드환경 재현 | `STATUS.md`, lock manifest, 변경 없는 호스트 기준 빌드/테스트 결과 또는 명시적 blocker |
| M1 | ARM32 툴체인, CRT/API, 최소 Win32 GUI/console/TLS probe | ARMNT import 리포트, 실제 RT에서 실행 로그 또는 PENDING-DEVICE |
| M2 | SDL3 surface, Lua 5.4, 글꼴/검색, 네이티브 core | 실기 창 표시/입력/열기/저장/검색 smoke test |
| M3 | 전체 Pragtical UI, Widget, Assistant 로딩 및 프로젝트 저장 | RT의 프로젝트 트리, 탭/분할/설정, Assistant UI, 일반 편집기 안정성 |
| M4 | 네트워크/TLS, API key OpenAI, stream/tool calls | 실기에서 직접 HTTPS, 최소 2파일 승인 수정, diff/취소/오류 테스트 |
| M5 | 공식 ChatGPT 로그인, 토큰 갱신/로그아웃 | 실제 적격 계정 동의+플랜 추론 성공, 또는 정책/브라우저 blocker 명시 |
| M6 | Cursor Cloud Agents API + 결과 관리 | 기존 계정 API key로 테스트 저장소 작업 생성/상태 조회/결과 검토, 충돌 안전 처리 |
| M7 | Codex 실제 에이전트 공식 경로 검증/구현 | 서비스 고유 세션/작업 결과, 별도 과금/권한 표시, 미지원 시 증거 기록 |
| M8 | 성능/장시간 안정화, 필수 사용자 경험 검증 | 실기 측정표, soak test, 회귀 테스트, release artifact |
| M9 | 배포/유지보수 문서 및 릴리스 | 버전·SHA·체크섬·라이선스·알려진 제한·실기 테스트 기록 |

M0/M1은 병행할 수 있다. M5~M7의 API 인증 설계와 fixture 테스트는 native core 포팅과 병행 가능하나 실기 합격은 별도로 관리한다. 기능을 미구현 상태로 출시하는 경우 preview/alpha 또는 제한 사항이 있는 버전으로 표시한다. 사용자 요구사항의 미충족을 감추지 않는다.

## 8. 테스트와 실사용 성능 기준

아래 수치는 **실측값이 아닌 초기 엔지니어링 목표(제안)** 이다. 사용자에게 성능을 보장하는 수치가 아니며, 실제 Surface RT 측정으로 조정한다. 일반 편집/검색 및 AI 스트리밍을 각각 독립적으로 검증한다.

### 8.1 성능 측정 정의

| 항목 | 초기 목표 | 측정 방법 |
|---|---|---|
| Cold start | 5초 이내 | 전원 재시작 후 프로세스 실행부터 첫 편집 가능 상태, 5회 기록 |
| Warm start | 3초 이내 | 정상 종료 후 재실행, 10회 기록 |
| Idle private memory | 150MB 이하 목표 | 본체/Assistant 로딩 후 idle, 관련 프로세스 합계, working set도 별도 기록 |
| 일반 편집 + Assistant | 250MB 이하 목표 | 1개 대화와 작은 프로젝트, 실제 private bytes peak 기록 |
| Idle CPU | 평균 5% 이하 목표 | 작업 없는 상태 60초, 전체 CPU 기준 및 샘플 간격 명시 |
| 키 입력 지연 | p95 100ms 이내 목표 | 입력 이벤트부터 변경 화면 표시까지 계측, 일반 텍스트 및 Unicode |
| UI 응답 | 검색/AI 중 500ms 이상 장시간 멈춤 최소화 | 응답성 계측, 장시간 작업을 취소 가능해야 함 |
| 프로젝트 검색 | 1,000개 파일 fixture, 5초 이내 목표 | fixture 크기/파일 수/검색 패턴 고정, 초기/반복 측정 분리 |
| 안정성 | 4시간 이상 연속, 크래시/데이터 손실 0건 | 30개 파일 반복 열기/편집, 여러 세션, suspend/resume |
| 장기 누수 | 안정화 이후 지속적인 메모리 증가 없음 | 동일 작업 반복, 각 세션 종료 후 메모리 추이 기록 |

네트워크 RTT, 모델 inference 시간, 공급자 대기시간은 IDE의 렌더링/입력 지연과 구분한다. 물리 메모리 2GB 기기이므로 페이징/저장장치 부하도 기록한다. 일반 PC에서의 수치를 Surface RT 벤치마크로 대신하지 않는다.

### 8.2 테스트 케이스

- RT-001: ARMNT PE/의존 DLL 검사. RT 8.1에서 새 설치 후 실행, 종료, 재실행.
- RT-002: GUI 및 키보드/터치/IME, 한글 파일명과 Unicode 문자열, 스크롤/탭/분할/클립보드.
- RT-003: 여러 파일 열기, 변경/저장, 읽기 전용 파일, CRLF/BOM 유지, 강제 종료 후 복구.
- RT-004: 프로젝트 트리/검색/정규식, 파일 감시, 외부에서 변경된 파일 감지. UNC 경로/네트워크 드라이브는 가능한 경우 별도 측정하고 네트워크 불통 시 UI가 멈추지 않는지 확인.
- RT-005: SDL surface 렌더러 강제 및 폰트 fallback. GPU/오디오 미지원 시 전체 실행이 실패하지 않을 것.
- RT-006: 네트워크 없는 상태에서 일반 편집기 사용 및 저장. 재접속 후 AI 이용 복구.
- AI-001: 실제 OpenAI API 키로 RT에서 스트리밍 직접 요청 성공. UI가 동시 편집에 응답.
- AI-002: 임의 언어 비종속 fixture의 두 텍스트 파일을 읽고 관련 변경을 제안. 승인 후 두 파일 수정, diff 일치, 미승인 변경 0건. fixture 외 경로 쓰기 금지.
- AI-003: 사용자가 변경 거부 또는 취소하면 파일이 보존됨. 수정 중 외부 변경, 읽기 전용, 디스크 오류, 부분 실패 복구.
- AI-004: TLS 잘못된 인증서 및 hostname 실패, 401/403/429/500, 네트워크 중단, SSE 중간 절단/UTF-8 분할 처리. 자동 비밀정보 로깅 금지.
- AI-005: ChatGPT 공식 로그인/동의/플랜 inference, state mismatch, 만료/갱신, 로그아웃 및 철회, 거절 시 안전한 종료.
- AI-006: Cursor API key로 remote fixture repo 작업 시작, agent/run ID 저장, 상태 조회, 지원되는 경우 후속 요청/취소, 결과 확인. 재실행 후 상태 복원.
- AI-007: 원격 변경과 RT 미저장/로컬 수정의 충돌. 승인 없는 push/merge/덮어쓰기 없음.
- AI-008: Codex 실제 에이전트 기능이 구현된 경우 세션 시작/결과 검증 및 별도 권한/과금 표시. 단순 OpenAI 채팅을 PASS 근거로 쓰지 않음.
- SEC-001: path traversal, junction/reparse point, 비밀정보 검색/유출 방지, 승인 없이 명령 실행 금지. 테스트는 전용 fixture 및 가짜 토큰을 사용.
- PERF-001: 8.1의 측정 기준으로 cold/warm/idle/검색/입력/스트리밍/4시간 soak 결과 수집.

호스트에서 실행 가능한 테스트는 Lua unit, JSON/SSE fixture, provider contract(mock), 파일 경계/patch/diff 회귀 테스트로 자동화한다. 실제 API 호출 테스트는 사용자 승인 하에 별도로 수행하고 제한된 비용/테스트 계정을 사용한다. CI에서 실제 비밀정보를 요구하는 테스트를 기본 브랜치에 강제하지 않는다. fixture에 특정 개발 스택을 필수화하지 않는다.

## 9. 저장소 구조 및 CI (권장안)

실제 upstream 파일을 임의로 이동시키지 않는다. 아래는 추가 파일의 논리적 구조다. 기존 저장소/CI 구조가 있다면 그에 맞춰 수정한다.

```text
pragtical-rt/
  [upstream Pragtical source tree 그대로 유지]
  AGENTS.md                      # 기존 파일이 있으면 존중하고 필요한 규칙만 추가
  docs/rt/
    HANDOFF.md                   # 이 문서
    STATUS.md                    # 마일스톤·실제 명령·증거·blocker
    ARCHITECTURE.md
    BUILD.md                     # 검증된 명령 및 툴체인 설치 절차
    COMPATIBILITY.md             # OS/API/CRT/ABI 지원표
    AI_PROVIDERS.md               # 인증·권한·과금·지원 기능 및 제한
    TEST_MATRIX.md
    PERFORMANCE.md               # 실측 결과와 측정 조건
    RELEASE.md
  toolchains/
    windows-rt-armv7.ini         # 실제 검증된 cross file
  patches/rt/                    # vendor patch가 필요할 때만; 출처/라이선스 기록
  scripts/rt/
    bootstrap.*                 # 재현 가능한 툴체인 준비
    build.*
    inspect-pe.*
    package.*
  tests/rt/
    smoke/
    fixtures/
    network/
  [Assistant pinned source 또는 기존 plugin 구조]
  [기존 CI에 RT build/test/package job 추가]
```

### 9.1 버전 관리 규칙

- origin과 upstream의 실제 연결 확인. repo가 비어 있는지 기존 작업이 있는지 확인하고 사용자 변경을 보존한다.
- upstream Pragtical tag/SHA, Assistant SHA, wrap dependency/patch digest, 툴체인 버전/해시를 기록한다. `latest`라는 문자열만 lock에 남기지 않는다.
- Assistant는 포크/서브모듈/고정 vendor 중 라이선스 및 upstream 관리가 쉬운 방법으로 선택한다. Cloud에서 submodule에 접근할 수 있는지 검증한다.
- 플랫폼별 변경은 가능한 작게 유지하고 기능 추가와 분리한다. upstream PR로 보낼 수 있는 일반 호환성 수정과 RT 전용 패치를 구분한다.
- 단계별 작은 커밋, 재현 명령, 테스트를 남긴다. 대규모 스타일 변경이나 불필요한 구조 개편 금지. 이미 존재하는 AGENTS.md 지침을 먼저 읽는다.
- 라이선스, 소스/패치 출처, 배포권이 없는 SDK/CRT는 별도 관리한다. 비밀정보 및 실제 사용자 프로젝트는 커밋하지 않는다.

### 9.2 CI 파이프라인

1. 고정된 소스/툴체인 및 의존성 확보 (네트워크 제약이 있는 Codex 환경에서는 접근 제한을 기록하고 승인된 입력 사용).
2. 호스트 기준 빌드/테스트로 upstream 회귀 확인.
3. ARM32 Win32 cross-build 및 target artifact 생성.
4. ARMNT 헤더, import dependency, 미지원 API, 아키텍처 혼입 자동 검사.
5. host-side Assistant/transport/permission fixture 테스트.
6. portable stage 패키징, 라이선스와 SHA-256 manifest 생성.
7. 실기기 smoke/성능/AI 테스트는 수동 별도 job 또는 문서화된 수동 gate. 로그 수신 전에는 미검증 표시.

빌드가 성공하면 `PASS-BUILD`로 표시할 수 있지만 이를 실기 실행 성공으로 바꾸지 않는다. 상태 값 예: `NOT-STARTED`, `IN-PROGRESS`, `PASS-HOST`, `PASS-BUILD`, `PENDING-DEVICE`, `PASS-DEVICE`, `BLOCKED`. 각 단계에 해당 상태의 근거를 붙인다.

## 10. 배포 및 릴리스 정책

제안 ZIP 이름: `pragtical-rt-<upstream-version>-rt.<revision>-winrt81-arm32.zip` (명명 규칙 예시).

```text
pragtical-rt/
  pragtical.exe
  data/                         # upstream 필수 runtime data
  [필요하고 재배포 허용되는 ARM32 DLL]
  [호환되는 Assistant와 플러그인]
  LICENSES/                     # upstream + dependency licenses
  README-RT.md
  BUILD-INFO.txt
  SHA256SUMS.txt
```

포터블 구조는 upstream data/userdir 규칙에 맞춰 검증한다. 다른 아키텍처의 실행 파일, 디버그 심볼, 개발 SDK, API key, 세션 기록, 실제 개발 프로젝트는 최종 배포에 넣지 않는다. 외부 CRT가 필요한 경우 정확한 ARM32 런타임 출처, 버전, 설치 조건을 README에 명시한다. 사용자 설정은 앱 업데이트와 분리하고, 기존 사용자 데이터를 삭제하지 않는다.

완성 릴리스의 정의는 실기기에서 M2~M4와 안정성/보안 gate를 통과하고, ChatGPT 로그인·Cursor Pro·Codex 연동의 구현/제한 상태가 명시되는 것이다. 사용자가 요구한 각 AI 경로가 실제로 모두 통과한 경우에만 full 기능 지원으로 표시한다. upstream 최신 버전을 추적하되 각 업데이트는 새 RT 검증을 거친다.

## 11. 주요 위험 및 대응

| 위험 | 대응 및 판단 기준 |
|---|---|
| 최신 SDL3/DirectWrite/GPU API가 RT에서 로딩 실패 | 선행 포팅 조사, PE imports와 동적 로딩 검사, surface 초기화 우선, 최소 호환 패치 |
| ARM32 ABI/CRT 불일치 | 작은 실기 probe에서 먼저 실패를 재현. 툴체인 및 라이브러리 동일 ABI 고정 |
| LuaJIT/FFI 또는 native plugin 문제 | Lua 5.4부터 시작, 필수 플러그인만 호환 수정, 비필수 플러그인은 분리 |
| HTTPS/TLS/CA 및 인증 브라우저 문제 | 최신 호환 TLS/CA, 안전한 OAuth, 인증서 검증 유지. 정식 로그인 불가 시 명시적으로 차단 |
| ChatGPT 계정/등록 제한 | 공식 OAuth 적격성/스코프 확인. API key와 별도 유지; 구독 우회 금지 |
| Cursor/Cloud API 변경 및 계정 권한 | 버전별 adapter와 contract fixture, 공식 명세 검증, 지원 여부 및 과금 표시 |
| Codex CLI/app-server의 ARM32 미지원 | 공식 hosted API 조사; 무리한 런타임 포팅 및 외부 개인 PC 의존은 기본안에서 제외 |
| 메모리/CPU 한계 | 작은 working set, 비동기 검색/스트림, bounded history/log, 실기 성능 gate |
| 사용자 파일 손상 | diff 승인, 경로 검증, 변경 충돌 검사, 복구 및 회귀 테스트 |
| Codex Cloud에서 실기/SDK 접근 불가 | 재현 가능한 ZIP/로그/실기 테스트 절차 제공, PENDING-DEVICE 기록 |

## 12. 첫 Codex 작업의 체크리스트

- [ ] 현재 저장소와 upstream remotes, 브랜치 및 기존 변경사항 확인.
- [ ] Pragtical 최신 안정 태그와 실제 SHA 확인, Assistant 최소 요구 버전/호환 SHA 고정.
- [ ] upstream 라이선스와 선행 RT 포팅 접근 가능 여부 및 재사용할 패치 출처 기록.
- [ ] `meson.build`, 옵션 정의, wrap, CI, Assistant manifest, network 및 provider 소스 조사.
- [ ] 실제 dependency/version/ABI/API/CRT 목록 작성.
- [ ] x64 host 기준의 Pragtical 빌드 및 테스트 시도, 결과 기록.
- [ ] 후보 RT 툴체인 1개 이상 선택하고 버전/설치/라이선스 고정.
- [ ] ARMNT Win32 console/GUI hello-world 및 PE import 검사.
- [ ] 실기 테스트 가능한 작은 ZIP 및 실행 지침 생성(빌드 성공 시).
- [ ] 첫 작업 보고서에 수행 명령, 결과, 파일 경로, PASS/FAIL/BLOCKED/PENDING-DEVICE, 다음 우선 작업 기록.

첫 단계에서 모든 기능을 한 번에 구현하지 않는다. 우선 RT 네이티브 ABI와 최신 upstream 호환 가능성을 증명하고, 이후 M2~M9의 게이트를 순서대로 닫는다.

---

## 13. 문서 작성 시 확인한 공개 출처 및 한계

| 출처 | 확인 사항 |
|---|---|
| https://pragtical.dev/ | 공식 홈페이지 최신 릴리스 공지 |
| https://pragtical.dev/blog/pragtical-v3160-release | 2026-11-24 v3.16.0 공지 |
| https://pragtical.dev/blog/pragtical-v3150-release | v3.15의 Windows MSVC 및 글꼴 기능 |
| https://pragtical.dev/docs/setup/building | Meson 옵션, 일반 Lua, renderer 선택, portable, networking |
| https://github.com/pragtical/assistant | Assistant의 3.15+ 요구사항, 공급자 및 도구, 세션/권한 구조 |
| https://github.com/armdevvel/mxe-STATIC | ARM32 Windows 크로스 빌드 참고 저장소 |
| https://wiki.libsdl.org/SDL3/README-windows | Win32 데스크톱과 WinRT/UWP 지원 구분 |
| https://developers.openai.com/siwc/token-sharing-open-source | 공식 ChatGPT plan usage OAuth 경로 |
| https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations | preview 요청 및 기능 제약 |
| https://docs.grok.com/build/agents-window/cloud-agent/api/endpoints | Cloud Agents v1 public beta 및 공식 작업 API |
| https://docs.grok.com/build/agents-window/account/pricing/legacy-cursor-plans | 기존 Pro 플랜의 Cloud Agents 포함 여부와 사용량 구분 |

위 출처는 설계 근거이며, 구현 시 최신 공식 문서와 고정된 소스코드가 우선한다. GitHub의 최신 태그 SHA, Lite XL RT 참고 저장소 일부, 실제 계정 권한과 서비스 과금, ARM32 빌드 성공 및 Surface RT 실기 동작은 이번 문서 작성에서 재현하지 못했다. 현재 연결된 `pragtical-rt` 저장소의 존재/브랜치도 확인하지 않았다. 위 문서의 저장소 구조, 성능 목표, 마일스톤과 인증 구현 우선순위는 요구사항을 충족하기 위한 설계 제안이며 아직 실행 결과가 아니다.
