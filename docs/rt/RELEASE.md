# Pragtical RT 3.16.0.1

Pragtical 3.16.0을 Surface RT 1세대의 Windows RT 8.1 데스크톱으로 포팅한 첫 배포판입니다. ARM32 포터블 ZIP이며, 타사 ARM32 데스크톱 앱을 실행할 수 있게 구성된 Windows RT 8.1을 대상으로 합니다.

## 설치와 실행

1. `pragtical-rt-3.16.0.1-winrt81-arm32.zip`을 새 폴더에 풀고 `pragtical.exe`를 실행합니다. 명령 프롬프트에서 CLI를 사용할 때는 `pragtical.com`을 실행합니다.
2. **File → Open Project**에서 작업할 폴더를 엽니다.
3. 업데이트할 때는 새 폴더에 압축을 풀고 기존 설치의 `user` 폴더를 백업하세요. 사용하던 설정과 데이터가 필요하면 옮기고, 이전 검증 ZIP의 테스트 플러그인은 이전 설치에 보관하세요.

ZIP에는 앱, Assistant 플러그인, TLS 인증서 번들 및 라이선스가 들어 있습니다. `BUILD-INFO.txt`에 소스 커밋과 툴체인이, `SHA256SUMS.txt`에 구성 파일별 체크섬이 있습니다. 릴리스에 첨부된 `.sha256` 파일로 ZIP 전체를 확인할 수 있습니다.

## Assistant

| 사용 방식 | 시작 위치 | 범위 |
| --- | --- | --- |
| OpenAI API 키 | **Tools → Assistant → OpenAI API Key → Enter Session Key…**. Assistant 대화에서 `Ctrl+M`으로 모델 선택 | OpenAI Responses 텍스트 대화. 키는 실행 중 메모리에 보관됩니다. |
| ChatGPT 구독 로그인 | **Tools → Assistant → ChatGPT Plan → Continue with ChatGPT…** | 브라우저 승인 후 텍스트 대화. 계정의 플랜 권한이 필요합니다. 로그인 정보는 Windows DPAPI로 보호합니다. |
| Cursor Cloud Agents | **Tools → Assistant → Cursor Cloud Workspace** | API 키로 GitHub 저장소의 원격 작업을 시작하고 결과를 확인합니다. 작업과 사용량은 Cursor 계정에서 관리합니다. |

로컬 파일을 읽고 수정하고 테스트하는 네이티브 Codex `app-server`는 ARM32 포팅을 진행 중입니다. Cursor의 작업 범위는 원격 저장소이며 편집기에서는 결과와 GitHub 검토 링크를 볼 수 있습니다.

## 실기 검증 상태

Surface RT에서 기본 편집, 한글 입력·파일 저장, 1,000개 파일 검색, OpenAI API 연결, ChatGPT 로그인·응답·로그아웃 및 Cursor의 첫 원격 작업을 확인했습니다. 빠른 검사에서 자동 텍스트 입력 지연은 p95 127ms로 목표 100ms를 넘었습니다. 4시간 검사는 실행 중이며, 실제 ChatGPT 토큰 갱신은 실기 확인을 대기합니다. [실기 검증 기록](https://github.com/che5ya/pragtical-rt/blob/rt-port/docs/rt/STATUS.md)

## English

This portable release targets the first-generation Surface RT running Windows RT 8.1 (ARM32) with desktop execution enabled. Extract the ZIP and run `pragtical.exe`. It includes the native editor, OpenAI API-key chat, ChatGPT plan sign-in, and Cursor Cloud Agents remote workspaces. Native Codex local automation is in development. The quick device test passed. The four-hour test report is pending.
