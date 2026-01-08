# Claude Remote

Claude Code CLI의 도구 권한 요청을 원격에서 승인/거부할 수 있는 시스템입니다.

다른 창에서 작업 중이거나, 모바일에서도 Claude Code의 권한 요청에 응답할 수 있습니다.

## 지원 플랫폼

| 플랫폼 | 설명 | 서버 필요 |
|--------|------|----------|
| **Windows Toast** | Windows 알림센터로 승인/거부 | 불필요 |
| **Mobile App** | Android/iOS 앱으로 원격 승인 | 필요 (PC 서버) |
| **Combined** | Windows + Mobile 동시 지원 | 선택적 |

## 빠른 시작

### Windows Toast만 사용 (가장 간단)

```bash
# 1. 의존성 설치
cd windows
pip install -r requirements.txt

# 2. Claude Code 설정 (~/.claude/settings.json)
```

```json
{
  "hooks": {
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "python /your/path/claude-remote/windows/hook_windows.py"
          }
        ]
      }
    ]
  }
}
```

3. Claude CLI에서 권한이 필요한 명령 실행 시 Windows 알림이 표시됩니다.

### Mobile App + Windows (Combined)

```bash
# 1. Windows 의존성 설치
cd windows
pip install -r requirements.txt

# 2. PC 서버 의존성 설치
cd ../pc
pip install -r requirements.txt

# 3. PC 서버 실행
python server.py

# 4. Flutter 앱 빌드 (Android)
cd ../app/permission_app
flutter pub get
flutter build apk --release
# APK 위치: build/app/outputs/flutter-apk/app-release.apk
```

Claude Code 설정 (`~/.claude/settings.json`):

```json
{
  "hooks": {
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "python /your/path/claude-remote/windows/hook_combined.py"
          }
        ]
      }
    ]
  }
}
```

## 아키텍처

### Windows Toast (단독)

```
Claude Code CLI
      │
      ▼ (PermissionRequest hook)
hook_windows.py
      │
      ▼
Windows Toast 알림
      │
      ▼ (Allow/Deny 버튼 클릭)
Claude Code에 응답 반환
```

### Mobile App

```
Claude Code CLI
      │
      ▼ (PermissionRequest hook)
   hook.py ──────────► PC Server (server.py)
                            │
                            ▼ WebSocket
                       Flutter App
                            │
                            ▼ (Allow/Deny)
                       PC Server
                            │
                            ▼
                    Claude Code에 응답 반환
```

### Combined (Windows + Mobile)

```
Claude Code CLI
      │
      ▼ (PermissionRequest hook)
hook_combined.py
      │
      ├──► Windows Toast ──► 버튼 클릭
      │                          │
      └──► PC Server ──► Mobile App ──► 버튼 클릭
                                            │
      ◄─────────── 먼저 응답한 쪽이 적용 ──────┘
```

## 폴더 구조

```
claude-remote/
├── windows/                    # Windows Toast 알림 시스템
│   ├── hook_windows.py         # Windows 전용 hook
│   ├── hook_combined.py        # Windows + Mobile 통합 hook
│   ├── test_toast.py           # 테스트 스크립트
│   ├── requirements.txt        # windows-toasts
│   └── README.md               # Windows 상세 문서
│
├── pc/                         # Mobile용 PC 서버
│   ├── server.py               # WebSocket/HTTP 서버
│   ├── hook.py                 # Mobile 전용 hook
│   └── requirements.txt        # websockets, aiohttp
│
├── app/                        # Mobile 앱
│   └── permission_app/         # Flutter 프로젝트
│       ├── lib/main.dart       # 앱 메인 코드
│       └── ...
│
└── hook-settings.json          # 설정 예시
```

## 상세 설정

### Hook 매처 패턴

특정 도구만 hook 적용:

```json
{
  "hooks": {
    "PermissionRequest": [
      {
        "matcher": "Bash|Edit|Write",
        "hooks": [...]
      }
    ]
  }
}
```

### 모바일 앱 설정

1. 앱 설치 후 실행
2. PC 서버의 IP 주소 입력 (서버 시작 시 표시됨)
3. "Connect" 버튼 클릭
4. 연결되면 권한 요청 알림을 받을 수 있음
5. **배터리 설정**: 설정 → 앱 → Claude Permission → 배터리 → "제한 없음" 선택
   - 백그라운드에서 알림을 안정적으로 받으려면 필수입니다.

## 요구사항

### Windows Toast
- Windows 10/11
- Python 3.9+
- `windows-toasts` 패키지

### Mobile App
- PC: Python 3.9+, `websockets`, `aiohttp`
- 앱: Flutter 3.x
- 같은 네트워크에 연결되어 있어야 함

## 제한사항

- **CLI 전용**: VS Code 확장에서는 hooks가 지원되지 않습니다.
  - VS Code에서 사용하려면 내장 터미널에서 `claude` CLI를 직접 실행하세요.

## 문제 해결

### Windows Toast가 표시되지 않음
```bash
# 테스트 실행
cd windows
python test_toast.py
```

### 모바일 앱이 연결되지 않음
1. PC와 모바일이 같은 네트워크에 있는지 확인
2. 방화벽에서 포트 8765, 8766 허용
3. 서버 IP 주소 재확인

### Hook이 작동하지 않음
1. `~/.claude/settings.json` 경로 확인
2. Python 경로가 올바른지 확인
3. Claude CLI 재시작

## 라이선스

MIT
