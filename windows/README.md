# Claude Code Windows Toast Permission

Claude Code CLI에서 권한 요청 시 Windows Toast 알림으로 Allow/Deny를 선택할 수 있는 시스템입니다.

## 구조

```
Claude Code CLI → hook_combined.py → Windows Toast 알림 → Allow/Deny 클릭
                                   → Mobile 앱 (선택)
```

## 요구사항

- Windows 10/11
- Python 3.9+
- Claude Code CLI

## 설치

```bash
cd claude-remote/windows
pip install -r requirements.txt
```

## 설정

`~/.claude/settings.json`에 추가:

```json
{
  "hooks": {
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "python c:/GitHub/AI-driven-work/claude-remote/windows/hook_combined.py",
            "timeout": 60
          }
        ]
      }
    ]
  }
}
```

> **경로 수정 필요**: `command`의 경로를 본인 환경에 맞게 변경하세요.

## 사용법

1. 터미널에서 `claude` 실행
2. 권한이 필요한 명령 요청 (예: "test.txt 만들어줘")
3. Windows Toast 알림이 뜸
4. Allow/Deny 버튼 클릭

## 파일 설명

| 파일 | 설명 |
|------|------|
| `hook_combined.py` | 메인 hook - Windows Toast + Mobile 앱 동시 지원 |
| `hook_windows.py` | Windows Toast 전용 (단순 버전) |
| `requirements.txt` | 의존성 (`windows-toasts`) |
| `test_toast.py` | 테스트용 스크립트 |

## 동작 원리

1. Claude Code가 권한 필요 시 `settings.json`의 hook 확인
2. `hook_combined.py` 자동 실행 (프로세스 생성)
3. `windows-toasts` 라이브러리로 Toast 알림 표시
4. 버튼 클릭 시 응답 반환 후 프로세스 종료

**별도 서버 없이** Claude CLI가 직접 hook을 실행합니다.

## 모바일 앱과 함께 사용

`hook_combined.py`는 Windows Toast와 모바일 앱에 **동시에** 알림을 보냅니다.
먼저 응답한 쪽의 결정이 적용됩니다.

모바일 앱 사용 시:
```bash
cd ../pc
python server.py
```

## 제한사항

- **CLI에서만 작동** - VS Code 확장은 hooks 미지원
- VS Code에서 사용하려면 내장 터미널에서 `claude` CLI 실행

## 라이브러리

[windows-toasts](https://github.com/DatGuy1/Windows-Toasts) - Windows SDK 바인딩으로 Toast 알림 생성
