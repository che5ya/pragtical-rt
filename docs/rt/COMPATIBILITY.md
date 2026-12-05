# RT 초기 호환성 감사

| 구성 | 소스에서 확인한 경로 | RT 검증 |
| --- | --- | --- |
| ABI·CRT | LLVM-MinGW 20261202 MSVCRT, LLVM 23.1.7, `armv7-w64-windows-gnu`. ARMv7-A Thumb-2, PE32 ARMNT 0x01C4, NT 6.3. | smoke PE 검사 통과. `_setjmp` / `longjmp`, ARM unwind, RT 8.1의 실제 CRT export는 PENDING-DEVICE. |
| SDL3 및 그래픽 | `meson.build`가 SDL 3.4.20을 CMake static 서브프로젝트로 사용. `renderer_backend=surface`는 기본 선택이다. RT 구성에서도 SDL GPU/DirectX/D3D 렌더러 및 Vulkan 경로가 설정에 남는다. | 오래된 Windows API import와 동적 로딩을 직접 확인해야 한다. |
| 코어 Lua와 검색 | RT에 Lua 5.4.8, PCRE2 10.49, linenoise를 선택. Linux 기준 편집기는 LuaJIT, PPM은 별도 Lua를 사용한다. | C 오류 복구와 모듈 ABI 확인 후 RT의 Lua/정규식 fixture 실행. |
| 이미지·글꼴 | SDL3_image 3.4.8, libpng 1.6.59, FreeType 2.15.0, HarfBuzz 13.0.1. `src/fallbackfont.c`가 `DWriteCreateFactory`, `IDWriteFactory2` 및 선택적인 `IDWriteFontFace5`를 사용한다. | 시스템 폰트 fallback, 한글 표시, IME 실기 검사. |
| 파일·프로세스 | Win32 dirmonitor와 SDL 프로세스 래퍼. 선택한 GNU 빌드에서는 libiconv가 발견되지 않는다. | Unicode 파일/경로, 읽기·쓰기, 디렉터리 감시, 파이프, 자식 종료를 따로 체크. 코드 페이지 변환을 검증. |
| 오디오 | SDL3_mixer 3.2.4 + Opus 1.6.1, Opusfile 0.12, Ogg 1.3.6. | Opus CPU 런타임 감지를 끄는 공식 옵션으로 컴파일. 디코더 유지. 실제 장치 초기화와 무장치 fallback 미검증. |
| 네트워크 | SDL3_net 3.2.0과 mbedTLS 4.2.0. `src/api/net.c`는 CA 로딩 실패 시 `MBEDTLS_SSL_VERIFY_NONE`로 진행하고 `data/core/http.lua`는 CA가 없으면 다운로드를 시도한다. | M4 보안 차단 요건. 신뢰할 수 있는 CA 제공 및 fail-closed 검증과 회귀 테스트 전까지 Windows 빌드를 서비스 호출에 사용하지 않는다. |
| Widget·PPM | Widget·themes·language addons의 wrap 핀 유지. `-Dppm=false`는 초기 교차 빌드 옵션이다. | 수동으로 설치한 고정 Assistant가 먼저 필요하다. PPM 대상 바이너리를 배포하려면 별도 ARMNT 및 업데이트 보안 검증을 거친다. |
| Assistant | MIT, manifest 0.2.1 / Pragtical 3.15.0 이상. UI는 Widget과 `core.storage` 사용. `agent/openai.lua`에 `/v1/responses`, SSE·tool 처리 및 API 키용 설정이 존재한다. | 로컬 fixture와 서비스 호출을 별도 검증한다. upstream API 키 자격증명은 환경변수 방식이고 RT 보안 저장소는 후속이다. |
| ChatGPT·Cursor·Codex | Codex adapter는 별도 `codex app-server` 프로세스와 JSON-RPC를 사용한다. ACP adapter는 별도 실행 환경을 요구할 수 있다. | 공식 로그인·Cursor Cloud Agents·Codex 서비스 세션 구현 및 검증은 M5–M7. 현재 사용 권한, 실제 API 과금, ARM32 런타임은 미검증. |

선행 [Lite XL RT](https://github.com/hamed7ir/lite-xl-rt) 코드는 MIT다.
고정 커밋의 `README-ARM32.md`에 따르면 SDL 3.2.14와 MSVC 기반 CRT에 대해
Windows RT 실기 검증을 수행했고, clang-cl 18.1.8의 ARM32 `setjmp` frame
인수에 수정이 필요했다. 그 사례의 MSVC/SDK, 수정 컴파일러 및 시험 결과를
이번 GNU/MSVCRT 조합에 적용된 증거로 취급하지 않는다. 현재는 선행 패치를
복사하지 않았다. 소스·wrap 버전·라이선스 조사와 오버레이 파일 SHA-256은
[sources.lock.json](sources.lock.json)에 있다. 제품 패키징 시 사용된 코드와
폰트별 원본 라이선스 및 notices를 함께 제공한다.
