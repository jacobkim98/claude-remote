#!/usr/bin/env python3
"""
Claude Code Permission Hook - Combined (Windows + Mobile)
- Windows Toast와 Mobile 앱 동시에 알림
- 먼저 응답한 쪽의 결정 사용
"""

import sys
import json
import threading
import urllib.request
import urllib.error
import time

# Windows Toast 관련
try:
    from windows_toasts import InteractableWindowsToaster, Toast, ToastActivatedEventArgs, ToastButton
    WINDOWS_TOAST_AVAILABLE = True
except ImportError:
    WINDOWS_TOAST_AVAILABLE = False

# 모바일 서버 설정
MOBILE_SERVER_URL = "http://localhost:8765"

# 응답 저장용 (공유)
response_event = threading.Event()
user_decision = None
decision_lock = threading.Lock()


def set_decision(decision: str) -> bool:
    """결정 설정 (먼저 설정한 쪽이 이김)"""
    global user_decision
    with decision_lock:
        if user_decision is None:
            user_decision = decision
            response_event.set()
            return True
        return False


# ===== Windows Toast =====
def on_toast_activated(args: ToastActivatedEventArgs):
    if args.arguments == "allow":
        set_decision("allow")
    else:
        set_decision("deny")


def on_toast_dismissed(args):
    pass  # 무시 - 모바일에서 응답할 수 있음


def on_toast_failed(args):
    pass  # 무시 - 모바일에서 응답할 수 있음


def show_windows_toast(tool_name: str, tool_input: dict):
    """Windows Toast 표시 (별도 스레드에서 실행)"""
    if not WINDOWS_TOAST_AVAILABLE:
        return

    try:
        body = tool_name
        if isinstance(tool_input, dict):
            if "command" in tool_input:
                body = tool_input["command"]
            elif "file_path" in tool_input:
                body = tool_input["file_path"]

        if len(body) > 200:
            body = body[:197] + "..."

        toaster = InteractableWindowsToaster("Claude Code")
        toast = Toast()
        toast.text_fields = ["Claude Permission Request", body]
        toast.AddAction(ToastButton("Allow", "allow"))
        toast.AddAction(ToastButton("Deny", "deny"))
        toast.on_activated = on_toast_activated
        toast.on_dismissed = on_toast_dismissed
        toast.on_failed = on_toast_failed
        toaster.show_toast(toast)
    except Exception:
        pass


# ===== Mobile Server =====
def send_to_mobile(request_id: str, tool_name: str, tool_input: dict):
    """모바일 서버에 요청 전송 (별도 스레드에서 실행)"""
    payload = json.dumps({
        "request_id": request_id,
        "tool_name": tool_name,
        "tool_input": tool_input
    }).encode('utf-8')

    try:
        req = urllib.request.Request(
            MOBILE_SERVER_URL,
            data=payload,
            headers={'Content-Type': 'application/json'}
        )
        with urllib.request.urlopen(req, timeout=58) as response:
            result = json.loads(response.read().decode('utf-8'))
            decision = result.get("decision", "deny")
            set_decision(decision)
    except Exception:
        pass  # 무시 - Windows에서 응답할 수 있음


# ===== Output =====
def output_allow():
    output = {
        "hookSpecificOutput": {
            "hookEventName": "PermissionRequest",
            "decision": {"behavior": "allow"}
        }
    }
    print(json.dumps(output))


def output_deny(message=""):
    output = {
        "hookSpecificOutput": {
            "hookEventName": "PermissionRequest",
            "decision": {
                "behavior": "deny",
                "message": message if message else "거부됨"
            }
        }
    }
    print(json.dumps(output))


def main():
    global user_decision

    input_data = sys.stdin.read()

    try:
        request = json.loads(input_data)
    except json.JSONDecodeError:
        output_deny("JSON 파싱 실패")
        return

    tool_name = request.get("tool_name", "unknown")
    tool_input = request.get("tool_input", {})
    session_id = request.get("session_id", "")
    request_id = f"{session_id}_{time.time()}"

    # 초기화
    user_decision = None
    response_event.clear()

    # Windows Toast 스레드
    toast_thread = threading.Thread(
        target=show_windows_toast,
        args=(tool_name, tool_input),
        daemon=True
    )
    toast_thread.start()

    # Mobile 서버 스레드
    mobile_thread = threading.Thread(
        target=send_to_mobile,
        args=(request_id, tool_name, tool_input),
        daemon=True
    )
    mobile_thread.start()

    # 응답 대기 (55초)
    response_event.wait(timeout=55)

    if user_decision == "allow":
        output_allow()
    elif user_decision == "deny":
        output_deny()
    else:
        # 둘 다 응답 없음 - VS Code 다이얼로그로 폴백
        pass


if __name__ == "__main__":
    main()
