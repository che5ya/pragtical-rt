# Pragtical RT 상태

기준일 2026-12-07 (KST). [HANDOFF.md](HANDOFF.md)의 요구사항과 합격 기준을 적용한다.

| 단계 | 상태 | 증거 |
| --- | --- | --- |
| M0 소스·빌드 기준 | PASS-HOST (코어) | 공식 최신 안정 릴리스와 Assistant SHA 고정. 깨끗한 안정 태그 Linux 빌드 성공, 테스트 1,455 통과·6 건너뜀. Assistant의 장시간 전체 실행과 일부 파일 도구 검증은 미완료. |
| M1 ARM32 ABI | PASS-DEVICE (Win32 smoke) | Surface RT 1 / Windows RT 8.1에서 콘솔 5개 검사와 GUI 한글 표시 확인. 콘솔·GUI 종료 코드 0. 편집기 전체 API와 TLS는 후속 검증. |
| M2 SDL3·코어 | PASS-DEVICE | Surface RT 1에서 SDL surface 편집기, 프로젝트 트리, 두 탭, 한글 표시·입력, UTF-8 한글 파일명 저장과 다시 열기, 프로젝트 검색 확인. |
| M3 Assistant UI·프로젝트 세션 | PASS-DEVICE (사용자 보고) | 사용자가 RT에서 오프라인 Assistant 검사 절차가 정상이라고 확인했다. Linux의 별도 프로세스 복원도 통과. |
| M4 네트워크·OpenAI | PASS-DEVICE (통합 검증) | Surface RT에서 자동 검사 14건 통과, 실제 Responses 요청에서 승인한 두 fixture 수정과 응답 완료 확인. 스트리밍 중 입력 반응은 사용자 확인. |
| M5 공식 ChatGPT 로그인 | PASS-DEVICE (로그인·동의·첫 응답·로그아웃) / 실제 토큰 갱신 대기 | Surface RT의 자동 검사 14건 통과. 실제 ChatGPT 플랜 권한과 스트리밍 완료, 로그아웃을 확인했다. 토큰 갱신은 호스트 모의 공급자로 검증했다. |
| M6 Cursor Cloud Agents | ACCEPTED (첫 작업·결과 조회) | Surface RT의 실제 저장소 작업과 한국어 응답을 사용자가 수용했다. |
| M7 Codex 에이전트 | PASS-DEVICE (Rust 런타임) / app-server 포팅 중 | Surface RT에서 스레드·난수·자식 프로세스·stdout 파이프 검사 통과. ARM32 app-server 전체 빌드는 Windows 바인딩에서 막혔다. |
| M8 성능·실사용 안정화 | PASS-DEVICE (빠른 기능 검사) / 성능 목표·장시간 검증 대기 | Surface RT에서 검색·스트림 중 편집·한글 저장과 다시 열기 통과. 합성 입력 지연 p95 127.16ms. |
| M9 배포·릴리스 | IN-PROGRESS (3.16.0.1) | Windows RT 8.1용 정식 릴리스 패키지와 체크섬을 준비한다. |

## M0 저장소 및 기준 확인

착수 시 로컬 `work`가 깨끗했고 `origin/master`와 공식 upstream `master`는
모두 `91f814cc3977af864ab3b8a26be263424652fa3e`였다. 등록된 remote는 개인
포크 `origin`이며 읽기만 검증했다. 공식 `releases/latest`와
`git ls-remote --tags`가 확인한 최신 안정 태그는
`v3.16.0` (`862c173c6e278de024afd2c986f120a44e52aeb8`)이다. 포크는 이 태그보다
8커밋 앞서 있어, 태그 검증은 별도 체크아웃에서 했다.

- `git ls-remote https://github.com/pragtical/assistant.git HEAD`에서
  `90022e87bdddacf664d5c7b65cf9ced1752e6717`을 골랐다. manifest는 Assistant
  0.2.1, 최소 Pragtical 3.15.0. Widget과 `core.storage` 사용을 확인했다.
- `scripts/rt/verify-baseline.py`로 두 태그/커밋, wrap 원본·해결된 git 참조,
  압축파일 SHA-256, 오버레이 해시를 대조했다.
  [sources.lock.json](sources.lock.json)과 [COMPATIBILITY.md](COMPATIBILITY.md)에
  의존성·라이선스·ABI·API 감사를 기록했다.
- 선행 Lite XL RT의 `c4ec353675e84329c383f3d3f68e5d253ae73a39` 및 공개 RT 브랜치
  접근 확인. MSVC/SDK 기반 SDL 3.2.14 실기 기록 및 ARM32 오류 복구 문제는
  참고 근거로만 사용한다. 패치는 복사하지 않았다.
- `meson setup --wrap-mode=forcefallback -Dportable=true --buildtype=debugoptimized build`,
  `meson compile -C build -j 3`, `SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy
  tini -s -- ./scripts/run-local build test scripts/lua/tests`를 안정 태그에서
  실행했다. 71개 파일, 총 1,461. 1,455 통과, 0 실패, 6 건너뜀. 건너뛴
  항목은 Windows 경로, SDLGPU, 선택형 오디오 테스트다.
  로그는 `/workspace/scratch/pragtical-stable-{setup,build,tests}.log`.
- Assistant 전체 테스트는 기본 플러그인 경로에 설치 후 수행했다. LuaJIT 컴파일러를
  끈 재시도에서 998 통과, 6 실패, 4 건너뜀. 자원 고갈 시점에 폰트 복사 2건과
  파일 열기 4건이 실패했고, 건너뛴 4건은 외부 `luajit`가 필요한 MCP fixture다.
  파일별 프로세스 분리 결과는 아래에 기록한다. 실제 AI 인증·과금 요청은
  수행하지 않았다.
- Linux Lua 5.4에서 `scripts/rt/test-assistant.sh`로 파일별 실행했다. 완료한
  39개 파일은 785 통과, 33 실패, 4 건너뜀. `agent.lua`, `backend_http.lua`,
  `tools.lua`는 파일 검색·목록 테스트 전후에 30초 제한으로 종료되어 집계에서 제외했다.
  MCP 실패 33건은 Lua 5.4에 없는 전역 `unpack` 호출에서 재현됐다.
  고정 소스에 [Assistant 호환 패치](../../patches/rt/assistant-lua54-unpack.patch)를 적용한
  별도 검사에서 `mcp.lua` 78건 전부 통과했다. 패치는 아직 RT 포터블 제품에 포함하지 않았다.
  로그는 `/workspace/scratch/pragtical-assistant-verified-tests.log`와
  `/workspace/scratch/pragtical-assistant-mcp-patched.log`.

## M1 ARM32 빌드와 회귀 검증

- `scripts/rt/bootstrap-toolchain.sh /workspace/scratch/rt-tools`로 공식
  LLVM-MinGW 20261202 MSVCRT x86_64 Linux 아카이브의 SHA-256을 검증했다.
  컴파일러는 Clang 23.1.7, ARMv7-A Thumb-2. 기존 RT 사례의 clang-cl/MSVC와는
  CRT와 ABI가 다르므로 별도의 실기 gate를 둔다.
- `scripts/rt/build-smoke.sh`, `unzip -t`, `sha256sum -c SHA256SUMS.txt` 통과.
  `build-rt-smoke/pragtical-rt-win32-smoke.zip`에 콘솔·GUI, PE/import/unwind 보고서,
  디스어셈블리, 실행 방법과 라이선스를 넣었다. 두 프로그램이 NT 6.3의 ARMNT
  PE32이고 DLL이 kernel32, msvcrt, ws2_32 및 GUI의 user32인지 검사했다.
- 편집기 교차 빌드는 [BUILD.md](BUILD.md)의 설정을 사용했다. Meson cross file에
  CMake를 명시하고 Opus의 GNU ARM32 Windows CPU 감지를 `-Dopus:rtcd=disabled`로
  끈 뒤, Lua 5.4에 없는 `luaL_optint` / `luaL_checkint`를 정수 호환 API로 바꿨다.
  `bit` fallback의 64비트 정수 동작으로 깨졌던 WebSocket handshake는 기존
  BitOp 모듈을 PUC Lua에도 등록해 복구했다.
- 동일한 두 호환 수정을 적용한 Linux PUC Lua 5.4 빌드에서 기존
  `bit.lua`, `net.lua`, `http.lua`, `websocket.lua` 전체 15건 통과.
  `thread.lua`의 코어 스레드 테스트 15건도 통과했다. 로그는
  `/workspace/scratch/pragtical-host-lua54-fixed-*.log`와
  `/workspace/scratch/pragtical-host-lua54-extra-thread.log`.
- 수정 후 포크의 기본 LuaJIT Linux 전체 테스트 재실행은 71개 파일,
  1,461 통과, 0 실패, 6 건너뜀. 로그는
  `/workspace/scratch/pragtical-fork-full-tests.log`.
- 최종 교차 빌드에서 `pragtical.exe`와 `pragtical.com`을 링크했다. 두 파일이
  PE32 ARMNT, NT 6.3 및 각 GUI/CUI subsystem인지 확인했다. 둘 모두
  `msvcrt.dll`, `DWrite.dll`, `dwmapi.dll`, `bcrypt.dll` 등을 import한다.
  전체 정적 import는 `/workspace/scratch/pragtical-arm32-pragtical.{exe,com}.pe.txt`,
  빌드 로그는 `/workspace/scratch/pragtical-rt-cross-build-final.log`.
- `.github/workflows/rt-smoke.yml`에 toolchain 검증·ARMNT 빌드·PE 검사·ZIP
  artifact를 추가했다. 같은 명령을 Cloud에서 성공했다. GitHub Actions에서의
  워크플로 실행 기록은 아직 없다.

### 2026-12-06 Surface RT 1 실기 결과

사용자가 제공한 콘솔·GUI 캡처에서 Windows 버전 `6.3.9600`과
[Win32 smoke 절차](../../tests/rt/smoke/README.md)의 결과를 확인했다.

- `console.exe > console-log.txt 2>&1` 후 종료 코드 `0`. `setjmp / longjmp`,
  Win32 스레드 콜백, Unicode 임시 파일 읽기·쓰기, Winsock 루프백 bind,
  시스템 DLL export 조회가 모두 `PASS`였다.
- `start "" /wait gui.exe`에서 `ARM32 Win32 checks passed. 한글` 메시지가 표시됐고,
  창을 닫은 후 종료 코드가 `0`이었다.

이 결과로 사용한 ARM32 툴체인과 기본 Win32/CRT 동작의 실기 검증을 통과했다.
편집기에서 추가로 사용하는 DLL과 지연 로딩 API, SDL3, 한글 입력 및 TLS는 별도로 검증한다.

## M2 편집기 실기 검증

안정 태그와 Lua 5.4 호환 커밋 `7651d499`로 빌드한 M1 편집기에서
`meson configure build-rt -Dnet=false`를 적용하고 교차 컴파일했다.
`scripts/rt/package-editor-smoke.sh`로 포터블 실행 파일, 데이터, 테스트 프로젝트,
라이선스, PE import 리포트 및 파일별 SHA-256을 패키징했다. 두 실행 파일의
PE32 ARMNT 0x01C4, NT 6.3, GUI/CUI subsystem과 HTTP·WebSocket 런타임이
포함되지 않았음을 확인했다. 파일은 `pragtical-rt-m2-editor-smoke.zip`, SHA-256은
`4884d8a8be0c78f7cf58e50f014b891cda037076db14f432d9e3b61de13d82c9`이다.
Cloud의 `33100` 서버에서 다운로드한 ZIP의 무결성과 내부 체크섬을 확인했다.

### 2026-12-06 Surface RT 1 실기 결과

- 사용자 캡처에서 `pragtical.com --version`의 `3.16.0 (git-862c173c)` 출력,
  `start "" /wait pragtical.exe smoke-project`의 GUI 실행 및 종료 코드 `0`을 확인했다.
- 프로젝트 트리에서 `sample.txt`와 `second.txt`가 각각 탭에 열렸고,
  `sample.txt`의 UTF-8 한글 문장이 화면에 표시됐다. 사용자가 입력도 정상이라고 확인했다.
- 후속 캡처에 `한글-저장.txt` 탭과 저장한 한글 문장이 표시됐다. 동일 문장의
  첨부 파일도 35바이트 UTF-8, CRLF로 정상 해석했다. `RT_` 프로젝트 검색에서
  `sample.txt` 3행과 `second.txt` 2행의 `RT_SMOKE_FIND`를 찾아 2개 파일에서
  2건이 나왔다. 제공된 테스트 프로젝트에서 표시된 시간은 0.12초였다.
  이 값은 일반적인 성능 목표나 실측 벤치마크로 사용하지 않는다.

## M3 오프라인 Assistant 패널과 세션

- M2에서 실기 확인한 `-Dnet=false` Lua 5.4 빌드에 Assistant
  `90022e87bdddacf664d5c7b65cf9ced1752e6717`과 `table.unpack` 호환 패치를 적용했다.
  패키지 전용 `RT Offline Smoke` 공급자는 Assistant의 등록 API와 UI·프로젝트 저장
  경로를 사용하며, 고정 응답만 반환한다. 실제 로그인과 서비스 연결은 M4 이후에 검증한다.
- Linux의 동일한 오프라인 Lua 5.4 구성에서 `pragtical test evidence/assistant-session.lua`
  두 테스트 모두 통과했다. 같은 프로젝트에서 `PRAGTICAL_RT_SMOKE_RESUME_ONLY=1`로
  새 프로세스를 실행한 복원 테스트도 통과했다. 로그는
  `/workspace/scratch/pragtical-rt-m3-host-{session,resume}.log`.
- `pragtical-rt-m3-assistant-smoke.zip`을 만들고 PE32 ARMNT, ZIP과 내부 파일
  체크섬을 Cloud의 `33100` 다운로드 서버에서 받은 사본으로 검증했다. SHA-256은
  `42826cb124a5324f61a039fc69286e4054c916613e8873dc7d31ba34bc188ccd`.
  사용자가 [Assistant 실기 절차](../../tests/rt/assistant-smoke/README-ASSISTANT.txt)가
  정상 동작했다고 확인했다. 이 결과는 오프라인 공급자 패널·저장·복원 검사다.

## M4 OpenAI HTTPS 및 첫 대화 시험

- 코어 수정 `f9f6bdf6`은 신뢰 번들이 누락·파싱 실패하면 소켓을 만들기 전에
  종료한다. 최소 TLS 1.2, 필수 서버 인증 및 호스트 이름 검증을 적용했다. 자동 CA
  다운로드를 제거하고 HTTPS 강등 및 인증 헤더가 있는 교차 출처 리디렉션을 차단했다.
- 패키지는 서명된 Debian 인덱스의 SHA-256으로 확인한 `ca-certificates` 패키지에서
  Mozilla 공개 루트만 사용한다. 배포의 신뢰 출처는 [sources.lock.json](sources.lock.json)에
  기록한다. Linux에서 패키지 CA 로딩을 확인했다. TLS 루프백 검사 6건,
  net 5건, HTTP 4건, WebSocket 4건 및 합성 키 검사 1건을 모두 통과했다.
  로그는 `/workspace/scratch/pragtical-rt-m4-*.log`.
- `pragtical-rt-m4-openai-probe.zip`을 교차 빌드했다. PE32 ARMNT와 Cloud 다운로드
  사본의 ZIP·파일별 체크섬을 확인했다. SHA-256은
  `dcda4f1295103e94486b9e822510f0e9d178ad4e32378266a0d184a77ffaee8b`.
- [키 없는 실기 HTTPS 검사와 첫 대화](../../tests/rt/openai-probe/README-OPENAI.txt)에서
  API 키는 마스킹 입력을 통해 프로세스 메모리에만 두며, 이 프로필의 OpenAI 공급자는
  공식 HTTPS 주소에만 전송한다.

### 2026-12-06 실기 HTTPS 통과 및 대화 호환 수정

- Surface RT의 `pragtical.com test evidence\openai-tls.lua` 결과는 1건 통과,
  0건 실패·건너뜀이었다. 인증서 및 호스트 이름 검증을 거친 키 없는 OpenAI HTTP 401을
  테스트가 확인했다. 첫 대화에서 `OpenAI / gpt-4.1 (low)`가 HTTP 400과 함께
  이 모델이 `reasoning.effort`를 지원하지 않는다고 응답했다.
- RT 대화 시험 프로필은 이제 모델의 서버 기본값을 사용한다. 호스트에서 실제
  Responses 요청 본문 생성 시 `gpt-4.1`과 `low`를 지정해도 `reasoning`이 생략되고
  입력 메시지가 보존됨을 확인했다. 마스킹 키·공식 주소 검사도 재통과했다.
- `pragtical-rt-m4-openai-hotfix.zip`은 `user/plugins/rt_openai_probe.lua`만 업데이트한다.
  SHA-256은 `711ff09f494aa1dcc1404aa23343603d71d335e701d8283b61943421b2689b11`.
  새 설치용 `pragtical-rt-m4-openai-probe-r2.zip`의 SHA-256은
  `f325ab44c13b7328ff95692144bba739008e5efcb0c96b75ad6dcbb5cbc70b07`이다.
  두 파일 모두 Cloud 서버에서 내려받아 내부 체크섬을 확인했다.
- 이 수정 시점에는 키를 다시 입력한 실기 대화, 프로젝트 도구 호출, 타 공급자 인증이
  남아 있었다.

### 2026-12-06 모델 선택과 추론 옵션

- 새 OpenAI 대화의 고정 `gpt-4.1` 기본값을 제거했다. 세션 키 입력 후 `Ctrl+M`으로
  공식 `/v1/models`를 조회하며, 알려진 임베딩·음성·이미지·모더레이션 모델을
  목록에서 제외한다. 모델을 선택하기 전에는 대화 요청을 전송하지 않는다.
- 기본 추론 설정은 `API default`다. 추론을 지원하는 모델에서는 사용자가 강도를
  선택할 수 있다. 알려진 비추론 모델에는 이 옵션을 보내지 않는다. 개별 강도 지원
  여부는 모델에 따라 다르며, 사용자가 선택한 모델과 옵션은 해당 대화에 저장된다.
- Linux의 모의 API 테스트에서 계정별 모델 목록 요청, UI 선택 및 요청 본문 반영을
  확인했다. 키 취급 및 GPT-4.1 회귀를 포함해 3건 모두 통과했다. 로그는
  `/workspace/scratch/pragtical-rt-m4-model-selection.log`.
- 기존 설치용 `pragtical-rt-m4-openai-model-picker.zip` SHA-256은
  `d4efba2bb411a89ed8adb7e7bcb04820726707833f09babad1db0ba780aa4cfb`.
  새 설치용 `pragtical-rt-m4-openai-probe-r3.zip` SHA-256은
  `b8ce29749f526dfaef4539816a7cb50bf52514ffe076ba74189f5a49d4082fcb`이다.
  두 ZIP의 HTTP 다운로드 사본과 내부 체크섬을 검증했다.

### 2026-12-06 Luna 대화 요청 호환 수정

- Surface RT에서 계정 모델 목록을 열고 `gpt-5.6-luna`를 선택해 전송했다.
  OpenAI Responses API는 해당 모델이 `temperature`를 지원하지 않아 HTTP 400을
  반환했다.
- RT OpenAI 시험 프로필의 대화·압축·제목 요청에서 `temperature`, `top_p`를
  생략해 모델의 API 기본값을 사용한다. Linux에서 모의 HTTP 응답으로 검사했다.
  직렬화된 `/v1/responses` 요청의 모델·입력·스트리밍 플래그와 한글 응답 조립을
  검증했다. 키·모델 선택·GPT-4.1 회귀를 포함해 4건 모두 통과했다. 로그는
  `/workspace/scratch/pragtical-rt-m4-sampling.log`.
- 기존 설치용 `pragtical-rt-m4-openai-sampling-hotfix.zip`의 SHA-256은
  `bd4d67dd1b2f84d2cf338216e160e61b7dfd4b6cf07ef079d438a7890c1b6fc9`이다.
  새 설치용 `pragtical-rt-m4-openai-probe-r4.zip`의 SHA-256은
  `1239c6be119e51530d5d4f59b8dffe47ad5e5b3b0c248e430cc8ae43ec0f0b50`이다.
  Cloud 내부에서 포트 `33100`으로 두 ZIP을 내려받아 내부 체크섬과 플러그인
  사본을 대조했다. 전체 ZIP의 실행 파일은 PE32 ARMv7이다.

### 2026-12-06 Surface RT에서 OpenAI 첫 대화 통과

- 사용자 화면에서 Surface RT 1 / Windows RT 8.1의 Assistant가
  `OpenAI / gpt-5.6-luna`로 “한국어로 한 줄 인사해줘.”를 보내고
  “안녕하세요! 반갑습니다.”를 표시한 뒤 `Idle` 상태로 돌아왔다.
  적용한 샘플링 핫픽스는 `945039c3`이다.
- 이 실기는 실제 OpenAI 응답 완료와 한글 표시를 확인했다. SSE 델타 조립은 앞선 모의
  시험에서 확인했다. [HANDOFF.md](HANDOFF.md)의 M4 도구 기준인 승인된 2파일 수정,
  diff 일치, 취소·오류 처리는 실기 검증 대기다.
- 후속 작업에 앞서 도구 경계를 확인했다. 첫 대화 시험 프로필은 `tool_calling`을 껐다.
  기존 도구의 프로젝트 경계는 경로 정규화와 접두어 비교를 사용하며 Windows의
  `system.absolute_path`는 `_wfullpath`를 호출한다. Windows junction·reparse point의
  실제 대상 경계를 검사해야 한다. 기존 구조화 패치는 승인 전에 읽은 내용을 승인 후
  다시 확인하지 않고 파일을 순차 저장한다. 승인 시점의 외부 변경 재검사와 부분 실패
  처리를 갖춘 뒤 두 파일 fixture로 검증한다.

### 2026-12-06 프로젝트 읽기 도구 시험

- OpenAI 시험 프로필은 패키지의 `smoke-project` 세션에만 `read_rt_smoke_sample`을
  노출한다. 매 호출마다 승인받고 `sample.txt`가 배포 당시 공개 테스트 파일과 정확히
  일치할 때만 반환한다. Autopilot, 파일 쓰기, 명령 실행은 이 읽기 시험에서 사용할 수 없다.
- Linux 모의 Responses API 시험 6건이 통과했다. 승인 전 대기, 승인 후
  `function_call_output`의 호출 ID·파일 내용, 거부 후 파일 내용 미전송, 다른 프로젝트·파일
  및 추가 인수 차단을 확인했다. 로그는 `/workspace/scratch/pragtical-rt-m4-fixture-read.log`.
- `pragtical-rt-m4-project-read.zip`을 만들었다. Cloud 내부 포트 `33100`으로 내려받은
  사본의 PE32 ARMNT, 내부 파일 체크섬과 플러그인·테스트 파일을 대조했다.
  SHA-256은 `42fdb4e2ca69bcb0f79b812b055ced7e76d6ae3630b9c191c2f4b51e95f29e68`이다.
  [실기 절차](../../tests/rt/openai-probe/README-OPENAI.txt)에 따라 `Allow`의
  `RT_SMOKE_FIND` 응답과 새 세션에서의 `Deny` 기록을 확인한다.

### 2026-12-06 OpenAI 도구 후속 요청 수정

- 사용자가 첨부한 `pragtical_result.txt`에서 실기의 `Calling read_rt_smoke_sample`과
  HTTP 400을 확인했다. OpenAI가 `function_call`에 대응하는 `reasoning` 항목을
  요구했다. 이 로그에서 승인·거부 최종 결과는 확인되지 않았다.
- RT OpenAI 프로필은 `reasoning.encrypted_content`를 요청하고, 완료한 추론 항목을
  대화 메모리에 보관한다. 후속 Responses 요청에서 추론 항목을 대응하는
  `function_call` 앞에 넣고 `function_call_output`의 호출 ID를 유지한다.
  세션을 다시 열면 화면의 대화 기록은 복원되고, 메모리의 추론 항목이 사라진 이전
  도구 호출·결과 쌍은 API 재전송에서 제외된다.
- 모의 Responses 테스트 6건 통과. 승인과 거부 양쪽에서 추론·호출·결과 순서 및
  호출 ID를 확인했다. 완료 이벤트의 암호화된 추론 값이 대화 기록에 쓰이지 않고,
  복원된 세션의 요청에 오래된 호출이 들어가지 않는 것도 확인했다. 로그는
  `/workspace/scratch/pragtical-rt-m4-reasoning-continuation.log`.
- 기존 설치용 `pragtical-rt-m4-project-read-hotfix.zip`의 SHA-256은
  `059b8682d819e8058913cd91a015ac1947b3226a38ac7de439e06d16cd18204a`이다.
  새 설치용 `pragtical-rt-m4-project-read-r2.zip`의 SHA-256은
  `b4078ccf5af6bd6e9e5eb53831648722b90c4d286e98eaabb5d6f2dd45460af1`이다.
  Cloud 내부 포트 `33100`으로 내려받아 ZIP 및 내부 체크섬을 검증했다.

### 2026-12-06 Surface RT에서 파일 읽기 통과

- 핫픽스 `e72c399a` 적용 후, 사용자 화면에서 Windows RT 8.1의 `smoke-project`
  세션이 `OpenAI / gpt-5.6-luna`의 `read_rt_smoke_sample` 호출을 표시했다.
  Assistant가 `sample.txt`의 마지막 줄인 `RT_SMOKE_FIND`를 답하고 `Idle`로
  돌아왔다. 읽기 도구 호출 및 결과 전달의 정상 흐름을 실기에서 확인했다.
- 후속 실기 화면에서 같은 대화의 두 번째 요청에
  `Calling read_rt_smoke_sample: (denied)`가 표시됐다. Assistant는 도구 실행이
  거부되어 `sample.txt`를 읽지 못했다고 응답했고 `Idle`로 돌아왔다. 해당 호출의
  거부와 이후 응답 완료를 실기에서 확인했다. 거부된 호출의 결과에 파일 내용이
  포함되지 않는 것은 앞선 호스트 모의 시험에서 확인했다.
- 이 시점에는 승인된 2파일 수정, diff 일치, 취소·오류 통합 검증이 남아 있었다.

### 2026-12-06 M4 통합 검증 패키지

- `pragtical-rt-m4-validation.zip`의 `Run-M4-Validation.cmd`가 자동 검사를
  실행한 뒤 같은 폴더의 편집기를 열고 `m4-validation.txt`에 결과를 모은다.
  [실기 절차](../../tests/rt/openai-probe/m4-validation/README-M4.txt)에 따라 사용자
  API 키를 입력하고 OpenAI에 프롬프트 한 번을 보내 두 파일의 diff를 승인한다.
  스트리밍 중 입력 반응은 편집기 종료 후 응답하면 같은 보고서에 기록된다.
- 검증 모드에서만 두 공개 fixture의 `pending` 상태를 `reviewed`로 바꾸는 도구를
  등록한다. 승인 전 diff 표시, 적용 직전 디스크 내용·미저장 버퍼 확인, 임시 파일
  준비, 부분 실패 시 원본 복원을 적용했다. 복원에 실패하면 백업을
  `m4-transaction`에 보존한다. 쓰기 권한은 이 두 fixture에 한정한다.
- Linux에서 자동 검사 13건이 두 번 연속 통과했다. 파일 거부·취소, 충돌, 잠김,
  두 번째 게시 실패 후 복구와 HTTP 401/403/429/500, 연결 중단, SSE 절단,
  UTF-8 경계 및 후속 요청 복구를 포함한다. 잘린 JSON 이벤트가 Lua 예외로
  처리되던 문제도 이 검사에서 발견해 수정했다.
- 모의 API로 배포 프로필의 실제 승인 경로와 보고서 기록을 별도로 검증했다.
  TLS 루프백 6건이 통과했다. Cloud의 공개 OpenAI HTTPS 검사는 DNS 오류로
  완료하지 못했다. Surface RT의 실행 스크립트는 키 없는 HTTPS 검사도 함께 실행한다.
  호스트 로그는 `/workspace/scratch/pragtical-rt-m4-validation-*.log`.
- 포트 `33100`에서 내려받은 ZIP의 PE32 ARMNT, 배치 파일 및 내부 체크섬을 검증했다.
  SHA-256은 `fa8f8d94d7cf5bedfe8c2def20c4bfcfccdfbe0ea6639822557574697474e9af`다.

### 2026-12-06 Surface RT에서 M4 통합 검증 통과

- 사용자 제공 `pragtical-rt-m4-validation.7z`에 포함된 보고서에서 Windows
  `6.3.9600`, Pragtical `3.16.0 (git-862c173c)`, 자동 검사 14건 통과·실패와
  건너뜀 0건, 자동 검사와 GUI 종료 코드 0을 확인했다. 실제 OpenAI HTTPS 검사가
  통과했고, 같은 실기에서 거부·취소·외부 변경·잠김·두 번째 게시 실패 후 복구와
  전송 오류를 자동 시험했다. 잠김·게시 실패와 HTTP/SSE 오류는 모의 입력을 사용했다.
- 보고서에 두 파일 변경의 diff 승인 요청, 승인, 수정 성공 및 실제 OpenAI 응답 성공이
  기록됐다. 캡처에는 `gpt-5.6-luna`의 `edit_rt_smoke_pair` 호출과 한글 완료 응답이
  표시됐다. 스트리밍 중 편집 입력 반응은 사용자가 통과로 기록했다.
- 보관된 파일을 배포 ZIP과 SHA-256으로 대조했다. 원본 595개 파일 중
  `smoke-project/m4-a.txt`와 `smoke-project/m4-b.txt`의 `state`만
  `reviewed`로 바뀌었고, 나머지 593개 원본 파일은 일치했다. 이 실기 쓰기 검증은
  공개 fixture 두 개를 대상으로 했다. 일반 작업공간 편집과 후속 공급자·릴리스 검증은
  별도 범위다.

## M5 공식 ChatGPT 로그인

### 2026-12-06 공식 등록 조건 및 ARM32 자격증명 검사

- [공식 등록 문서](https://developers.openai.com/siwc/token-sharing-open-source)와
  [프리뷰 제한](https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations)을
  다시 요청했다. 현재 Cloud의 강제된 HTTP 허용 목록에 `developers.openai.com`이
  없어 프록시 연결이 HTTP 403으로 거부됐다. 이 상태에서는 최신 앱 등록 자격,
  사용 가능한 OAuth 흐름과 구독 사용 권한을 확정할 수 없다.
- [ARM32 검사](../../tests/rt/m5-smoke/credentials.c)는 시스템 난수 두 번 생성,
  RFC 7636의 PKCE S256 벡터, DPAPI의 현재 사용자 범위 암호화·복호화, 다른
  선택적 엔트로피를 통한 복호화 거부를 검사한다. 합성 바이트만 사용하며 네트워크나
  자격증명 파일을 사용하지 않는다.
- [빌드 스크립트](../../scripts/rt/build-m5-smoke.sh)로 교차 컴파일하고 PE32 ARMNT,
  NT 6.3 서브시스템, `bcrypt.dll`·`crypt32.dll` 시스템 호출을 확인했다. PKCE
  벡터는 호스트 표준 라이브러리로 독립 대조했다. `m5-credentials.exe`의 SHA-256은
  `c3b7c817c647c6102cac3c626ae119d36d497dcb00d1c588603b307d1e8d3960`이다.
  난수와 DPAPI 호출의 실제 Windows RT 실행은 M5 통합 검증에 포함한다.

### 2026-12-06 편집기의 Windows DPAPI 연결

- Windows 편집기에 `dpapi.protect`와 `dpapi.unprotect`를 추가했다. Windows의
  현재 사용자 범위로 바이너리 데이터를 보호하고, 호출자가 지정한 용도를 DPAPI
  추가 엔트로피로 사용한다. 네이티브 출력 버퍼를 해제하기 전에 지운다.
  [DPAPI Lua API](../api/dpapi.lua)
- ARM32 GUI·콘솔 편집기와 공유 DPAPI 코드를 사용하는 검사 프로그램을 다시
  빌드했다. 두 편집기 실행 파일의 PE32 ARMNT, Windows 8.1 대상 및 DPAPI
  import를 확인했다. 새 `m5-credentials.exe`의 SHA-256은
  `09aa787a876668961c27dc2826815f55ecde2b27fa0dcfe6f556f84fdf64257f`이다.
- Linux에서는 Windows 전용 모듈이 노출되지 않는 검사 1건, net 5건, HTTP 4건이
  통과했다. Windows Lua 경로의 바이너리 왕복, 다른 용도·잘린 데이터 거부, 빈 용도
  입력 검사는 M5 실기 실행을 대기한다. [DPAPI 검증 코드](../../tests/rt/m5-smoke/dpapi.lua)
- `developers.openai.com`의 두 공식 문서 경로를 다시 확인했다. 현재 Cloud
  프록시는 여전히 HTTP 403으로 연결을 거부한다. 앱 등록, 브라우저 콜백,
  토큰 갱신·철회, ChatGPT 플랜 추론은 등록 조건을 확인한 뒤 검증한다.

### 2026-12-06 공식 ChatGPT 플랜 로그인 미리보기

- 허용 목록 갱신 후 공식 등록 문서와 프리뷰 제한 문서가 HTTP 200으로 열렸다.
  로컬 오픈소스 앱의 공식 공개 클라이언트 등록 경로를 확인했다. 첫 로그인에서
  `dynamic_agent_client`를 사용하고, 발급된 클라이언트 ID를 계정별로 보관한다.
  [등록 및 로그인](https://developers.openai.com/siwc/token-sharing-open-source/sign-in)
- 고정 IPv4 루프백 경로와 새 state·nonce·PKCE를 사용한다. 콜백을 받은 뒤
  공개 JWKS로 ID 토큰의 RS256 서명, 발급자, 대상, 시각, nonce와 계정 식별자를
  검증한다. OAuth 토큰 교환의 리디렉션을 차단했다. Windows DPAPI로 계정별
  자격증명을 보호하고 파일 교체와 배타적 잠금으로 갱신을 직렬화했다.
  [계정과 세션](https://developers.openai.com/siwc/token-sharing-open-source/profiles-and-sessions)
- `OpenAI (ChatGPT plan)`은 동의가 확인된 계정의 OAuth 토큰으로
  `api.openai.com/v1/responses`에 `store=false`, `stream=true` 텍스트 요청을
  보낸다. 모델은 해당 계정이 반환한 목록에서 선택한다. 이 미리보기는 텍스트
  대화를 대상으로 한다. [프리뷰 제한](https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations)
- Linux에서 M5 자동 검사 9건(Win32 CNG 1건 건너뜀), net 5건, HTTP 4건 통과.
  모의 공급자로 모델 선택, 첫 응답, 새 토큰 사용, 로그아웃을 추가 검증했다.
  ARM32 GUI·콘솔 실행 파일과 `Run-M5-Validation.cmd`를 패키징했다.
  SHA-256은 `02d5aaf3750bca36477105d17ebcb2f79b1a2b25a530a1e47f0fda2437b6d17f`이다.
- Surface RT에서 브라우저 로그인과 계정 동의, 첫 스트리밍 응답, 로그아웃을
  한 번의 실행 절차에서 확인한다. 실제 만료·갱신과 계정 정책은 실기에서
  따로 확인해야 한다. [M5 통합 검증 절차](../../tests/rt/m5-smoke/README-M5.txt)

### 2026-12-06 Surface RT에서 ChatGPT 플랜 로그인·대화·로그아웃 통과

- 사용자 제공 `m5-validation.txt`에서 Windows `6.3.9600`과 Pragtical
  `3.16.0 (git-862c173c)`를 확인했다. 세 파일의 자동 검사 14건이 모두 통과했다.
  Windows CNG 난수·SHA-256·RS256 검증, 루프백과 OAuth 검사, DPAPI 암호화·복호화,
  보호 파일의 배타적 잠금과 교체를 포함한다. 자동 검사와 GUI 종료 코드는 0이다.
- 실제 실행 보고서에 로그인 검증, ChatGPT 플랜 권한 부여, 스트리밍 응답 완료,
  로그아웃 성공이 기록됐다. 실제 토큰 만료 후 갱신과 재실행 후 계정 전환은
  이 실기 절차의 범위를 벗어나며, 갱신은 이전 호스트 모의 시험에서 확인했다.

## M6 Cursor Cloud Agents

### 2026-12-06 ARM32 연동 미리보기

- Cursor의 공식 SDK에서 `api.cursor.com`의 Bearer 인증, `/v1/me`, 작업 생성·
  목록, 에이전트와 실행 조회, 후속 요청 및 실행 취소의 요청·응답 구조를 대조했다.
  버전과 출처는 [sources.lock.json](sources.lock.json)에 고정했다. Cloud 프록시가
  공식 문서와 API에 연결을 거부해, 기존 Cursor Pro 계정의 API 키 발급·실행 권한과
  과금 정책은 확인 대기다. [Cursor SDK 1.5.5](https://www.npmjs.com/package/@cursor/sdk/v/1.5.5)
- Assistant 메뉴에 Cursor Cloud Workspace를 추가했다. GitHub 저장소, 시작 ref,
  프롬프트를 사용자가 확인하고 승인하면 원격 작업을 만든다. 생성 요청에서 현재
  브랜치 수정과 PR 자동 생성을 끈다. 후속 요청과 취소에도 별도 승인이 필요하다.
  결과 탭은 요약과 같은 저장소의 브랜치·PR을 표시한다. 로컬 변경 반영은 RT용 Git
  검증 후 별도로 진행한다.
- API 키는 편집기 메모리에만 보관한다. DPAPI로 보호한 로컬 기록에는 작업 좌표와
  요청 ID를 저장한다. 다시 실행하여 키를 입력하면 기존 작업을 조회할 수 있다.
  활성 작업은 5초 간격으로 조회하며 서버의 `Retry-After`와 오류 백오프를 적용한다.
  응답을 잃은 쓰기 요청은 재전송하지 않고 읽기 요청으로 확인한다.
- Linux Lua 5.4에서 자동 검사 8건, 실제 Assistant 메뉴·위젯과 모의 API를 연결한
  통합 검사 1건, net·HTTP·WebSocket 회귀 검사 13건을 통과했다. 실기에서
  확인할 항목은 사용자 계정 API 인증, 테스트 저장소의 작업과 변경 결과, 같은 실행
  절차에서 편집기를 다시 열었을 때의 복원이다. 시간이 허용되면 후속 요청과 취소도
  같은 보고서에 포함한다. [M6 실기 검증 절차](../../tests/rt/m6-smoke/README-M6.txt)
- 실기에서 검증한 M5 네이티브 바이너리에 M6 Lua 모듈을 넣었다. 포트 `33100`에서
  받은 `pragtical-rt-m6-validation.zip` 사본에서 PE32 ARMNT, Windows 6.3을
  대상으로 한 GUI·콘솔, DPAPI import, 검증 배치 `Run-M6-Validation.cmd`와
  내부 SHA-256을 확인했다. ZIP SHA-256은
  `14981083e4011de6f78de64c0ffd049dec32c5028d98441578bb2214d958456c`이다.

### 2026-12-06 Surface RT에서 첫 Cursor Cloud 작업 통과

- 사용자가 Cursor API 키를 입력하고 `che5ya/pragtical-rt`의 `rt-port`를
  시작 브랜치로 지정했다. 실기 화면의 Cursor Cloud Result Preview에서 에이전트와
  실행 ID, `FINISHED` 상태 및 Pragtical을 설명하는 한국어 응답을 확인했다.
  이 계정에서 원격 작업 생성, 완료 상태 조회, 결과 표시가 동작했다.
- 원격 작업 브랜치의 파일 변경 검토와 편집기 재실행 후 복원은 실기 확인을
  대기한다. 실제 후속 요청과 취소도 호스트 모의 API까지 검증했다.
- 사용자는 위 실기 화면으로 M6의 첫 작업과 결과를 수용했다. 파일 변경 검토,
  복원, 후속 요청·취소의 실기 검증은 후속 범위로 남긴다.

## M7 공식 Codex 에이전트 경로 1차 검토

- M5의 `OpenAI (ChatGPT plan)` 미리보기는 ChatGPT 계정 권한으로 Responses API의
  텍스트 대화를 사용한다. Codex app-server의 공식 플랜 연동도 같은 인증을 활용할
  수 있으며, 별도의 Codex 프로세스가 프로젝트 도구 실행, 승인, 세션 저장·복원을
  처리한다. 현재 Assistant의 Codex 어댑터는 `codex app-server`를 시작한다.
  [공식 app-server 연동](https://developers.openai.com/siwc/token-sharing-open-source/codex-app-server)
- 공식 최신 릴리스 조회 결과 `rust-v0.174.0`의 Windows app-server 배포는
  x64와 ARM64였다. Surface RT용 ARM32 실행은 검증되지 않았다.
  [Codex 릴리스](https://github.com/openai/codex/releases/tag/rust-v0.174.0)
- OpenAI가 호스팅하는 Agents API는 개발자 API 키와 프로젝트 권한으로 세션 및
  샌드박스 작업을 제공한다. M5에서 확인한 ChatGPT 플랜 권한과 별도로 검증해야 한다.
  [Agents API 시작하기](https://developers.openai.com/api/docs/guides/agents-api/quickstart)

### 2026-12-06 로컬 프로젝트 작업 검증과 네이티브 포팅 재개

- 사용자는 실제 Codex가 Surface RT의 지정 폴더에서 파일을 읽고, 승인 후 프로그램을
  수정하며, 테스트까지 실행하도록 M7을 재개했다. 합격 증거는 ARM32 app-server,
  실제 계정으로 내린 작업 지시, 승인과 최종 diff, 실제 테스트 종료 결과다.
- Codex `rust-v0.174.0`의 소스와 공식 Linux 실행 파일을 고정했다. 실제 app-server
  프로세스를 루프백 모의 모델에 연결했다. Codex가 생성된 값을 로컬 파일에서 읽고,
  승인 전에는 파일을 보존하며, 승인 후 두 파일을 변경하고 테스트 명령의 성공
  출력을 모델에 전달했다. 임시 프로젝트 바깥의 확인 파일은 그대로였다.
  [호스트 검사](../../tests/rt/m7-smoke/host_app_server.py)
- Rust 1.99.1에서 `thumbv7a-pc-windows-msvc` 표준 라이브러리를 소스에서 빌드하고,
  LLVM-MinGW의 CRT로 `m7-rust-smoke.exe`를 링크했다. PE32 ARMNT, NT 6.3 콘솔,
  `BCryptGenRandom` import를 확인했다. 이 ARM32 프로그램의 스레드와 자식 프로세스
  실행은 실기에서 확인해야 한다. 빌드한 EXE의 SHA-256은
  `5ccfbdf122448657ff99604de3886a57f9e284ea55af9936df2e94a373452492`다.
  [런타임 검사 빌드](BUILD.md#m7-codex-arm32-준비와-호스트-작업-검사)
- 원본 Cargo 체크아웃은 Chromium V8 서브모듈을 받는 도중 Cloud 프록시에서 403을
  받았다. 일치하는 V8 커밋의 소스만 가져온 별도 작업 트리에서 app-server의 ARM32
  타입 검사를 진행했다. `windows-sys 0.61.2`가 ARM32에서 `WSADATA`와 `SERVENT`를
  선언하도록 패치하고, LLVM-MinGW의 ARM32 헤더와 Rust의 크기·오프셋이 일치함을
  확인했다. 전체 app-server는 `PACKAGE_ID`, `MEMORY_BASIC_INFORMATION`,
  shell 및 최신 Windows 모듈 바인딩 등에서 33개 타입 오류가 남아 있다.
  로그는 `/workspace/scratch/pragtical-rt-m7/app-server-arm-check-winsock.log`다.

## M8 성능·실사용 안정화

- 기존 네트워크 활성 Lua 5.4 Linux 포터블 빌드에서 `doc`, `doc_reload`,
  `doc_search`, `projectsearch`, `search_ui`, `utf8` 회귀 검사 117건을
  통과했다. 로그는 `/workspace/scratch/pragtical-rt-m8-baseline.qVGxLa`에 있다.
- [실측 기준](HANDOFF.md#81-성능-측정-정의)에 따라 시작 시간, 메모리와 CPU,
  문서·프로젝트 검색, OpenAI 응답 중 편집, 4시간 연속 사용을 Surface RT에서
  확인한다. 위 호스트 실행은 기능 회귀 기준으로 사용한다.

### 2026-12-06 M7 런타임·M8 편집기 통합 검증

- `Run-M7-M8-Validation.cmd`가 M7 ARM32 Rust 런타임 확인과 M8 편집기 검사를
  실행하고 `m7-m8-validation.txt`에 모은다. Q는 빠른 검사이며 F는 10회 재시작,
  60초 유휴 측정, 4시간 이상 반복 편집을 포함한다. M7 Codex 실기 작업은
  app-server 빌드 후 별도로 판정한다. [실기 안내](../../tests/rt/m8-validation/README-M7-M8.txt)
- Linux Lua 5.4/Xvfb에서 첫 문서 프레임 감지와 종료, 1,000개 파일 두 번 검색
  (각 10건), 루프백 SSE 중 한글 입력, 30개 파일 저장·다시 열기를 확인했다.
  대기 시간을 줄인 반복 검사에서는 첫 편집과 후속 3회 편집을 확인했다.
  Surface RT의 4시간 데이터, 실제 OpenAI 연결, 물리 키보드·절전 복귀는
  실기 확인을 대기한다.
- ARM32 M8 측정기를 교차 컴파일했고 `K32GetProcessMemoryInfo` import를 확인했다.
  포트 `33100`에서 받은 ZIP 사본의 네 실행 파일 PE 헤더, 검증 배치, 1,000개
  테스트 파일 및 내부 SHA-256을 확인했다. ZIP SHA-256은
  `0668e3bd03f1d8f4ef8ba1694bc694e89f390e9e9fe10f535d00ee50cbc70efe`다.

### 2026-12-07 Surface RT 1에서 빠른 검사 통과

- 사용자 제공 `m7-m8-validation.txt`에서 Windows `6.3.9600`, ARM,
  Pragtical `3.16.0 (git-862c173c)`와 `quick` 모드를 확인했다. 보고서
  SHA-256은 `642e2cbb22027db58d1183553b858f60fe9681f4a236f5fc184e0f3a64cd4194`다.
- M7은 ARM32 Rust 스레드, 시스템 난수, 자식 프로세스와 stdout 파이프를 실기에서
  통과했다. 종료 코드 0이다. 실제 Codex app-server와 로컬 파일 수정은 포팅 후
  검증한다.
- M8은 편집기 세 번의 실행이 모두 정상 종료했다. 1,000개 파일 검색에서 각각
  10건을 찾았고, 루프백 SSE가 열린 동안 편집, 한글을 포함한 30개 파일 저장과
  다시 열기가 통과했다. M8 측정기 종료 코드도 0이다.

| 측정 | 빠른 검사 결과 | 해석 |
| --- | --- | --- |
| 첫 문서 프레임 | 첫 실행 3.625초, 재시작 3.016초, 측정 실행 3.000초 | 재시작 1회는 3초 목표보다 16ms 길었다. 전원 재시작 직후 반복 측정은 대기한다. |
| 유휴 메모리 | private peak 40.16MiB, working set peak 49.31MiB | 빠른 검사 구간의 측정치다. |
| 작업 구간을 포함한 최대 메모리 | private peak 40.92MiB, working set peak 50.10MiB | 전체 실행의 9개 표본 중 최대값이다. |
| 유휴 CPU | 3.86% | 전체 기기 CPU 시간 기준이며 빠른 검사에서 2초 간격으로 얻은 5개 표본을 사용했다. |
| 프로젝트 검색 | 첫 검색 0.382초, 반복 검색 0.410초 | 두 실행 모두 5초 목표 이내였다. |
| 합성 입력부터 화면 제출 감지까지 | p95 127.16ms, 30개 표본 | 초기 목표 100ms를 넘었다. 이 값은 자동화 코드가 프레임 제출을 확인할 때까지 포함한다. |

F 모드의 4시간 반복 편집과 60초 유휴 측정, 물리 키보드 응답, 절전 복귀 및
실제 OpenAI 스트림 중 편집은 후속 실기 항목이다.

## M9 정식 릴리스 3.16.0.1

- 사용자가 F 모드를 시작했고, 결과 수집과 릴리스 준비를 병행하기로 했다.
  포터블 배포판의 지원 범위, 설치와 업데이트 방법, 알려진 제한을
  [릴리스 노트](RELEASE.md)에 정리했다.
- RT 전용 태그는 `rt-3.16.0.1`이다. 네이티브 바이너리는 실기에서 검증한
  빌드에서 가져오고, 앱의 공급자와 사용자 설정을 별도 디렉터리에 배치한다.
