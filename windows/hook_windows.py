#!/usr/bin/env python3
"""
Claude Code Permission Hook for Windows
- Windows Toast Notification으로 권한 요청 표시
- 버튼 클릭으로 Allow/Deny 응답
- 별도 서버 없이 단독 실행
"""

import sys
import json
import threading
from windows_toasts import InteractableWindowsToaster, Toast, ToastActivatedEventArgs, ToastButton

# 응답 저장용
response_event = threading.Event()
user_decision = "deny"


def on_activated(args: ToastActivatedEventArgs):
    """토스트 버튼 클릭 핸들러"""
    global user_decision

    # args.arguments에 버튼 ID가 들어옴
    if args.arguments == "allow":
        user_decision = "allow"
    elif args.arguments == "deny":
        user_decision = "deny"
    else:
        # 알림 자체 클릭 (버튼 아님) - 기본 deny
        user_decision = "deny"

    response_event.set()


def on_dismissed(args):
    """토스트가 닫힌 경우 (타임아웃 또는 X 클릭)"""
    global user_decision
    user_decision = "deny"
    response_event.set()


def on_failed(args):
    """토스트 표시 실패"""
    global user_decision
    user_decision = "deny"
    response_event.set()


def show_permission_toast(tool_name: str, tool_input: dict) -> str:
    """Windows Toast 알림 표시하고 응답 대기"""
    global user_decision, response_event

    # 이벤트 초기화
    response_event.clear()
    user_decision = "deny"

    # 알림 내용 구성
    body = tool_name
    if isinstance(tool_input, dict):
        if "command" in tool_input:
            body = tool_input["command"]
        elif "file_path" in tool_input:
            body = tool_input["file_path"]

    # 내용이 너무 길면 자르기
    if len(body) > 200:
        body = body[:197] + "..."

    # InteractableWindowsToaster 사용 (버튼 액션 지원)
    toaster = InteractableWindowsToaster("Claude Code")
    toast = Toast()
    toast.text_fields = ["Claude Permission Request", body]

    # 버튼 추가
    toast.AddAction(ToastButton("Allow", "allow"))
    toast.AddAction(ToastButton("Deny", "deny"))

    # 이벤트 핸들러 등록
    toast.on_activated = on_activated
    toast.on_dismissed = on_dismissed
    toast.on_failed = on_failed

    # 토스트 표시
    toaster.show_toast(toast)

    # 응답 대기 (최대 55초 - Claude Code 타임아웃 전에)
    response_event.wait(timeout=55)

    return user_decision


def output_allow():
    """허용 응답 출력"""
    output = {
        "hookSpecificOutput": {
            "hookEventName": "PermissionRequest",
            "decision": {
                "behavior": "allow"
            }
        }
    }
    print(json.dumps(output))


def output_deny(message=""):
    """거부 응답 출력"""
    output = {
        "hookSpecificOutput": {
            "hookEventName": "PermissionRequest",
            "decision": {
                "behavior": "deny",
                "message": message if message else "Windows 알림에서 거부됨"
            }
        }
    }
    print(json.dumps(output))


def output_ask():
    """VS Code 다이얼로그로 폴백 - 아무것도 출력 안 함"""
    pass


def main():
    # stdin에서 Claude Code 요청 읽기
    input_data = sys.stdin.read()

    try:
        request = json.loads(input_data)
    except json.JSONDecodeError:
        output_deny("JSON 파싱 실패")
        return

    tool_name = request.get("tool_name", "unknown")
    tool_input = request.get("tool_input", {})

    try:
        # Windows Toast 알림 표시
        decision = show_permission_toast(tool_name, tool_input)

        if decision == "allow":
            output_allow()
        else:
            output_deny()

    except Exception as e:
        # Toast 실패 시 VS Code 다이얼로그로 폴백
        output_ask()


if __name__ == "__main__":
    main()
