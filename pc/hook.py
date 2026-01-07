#!/usr/bin/env python3
"""
Claude Code Permission Hook Script
- Claude Code에서 권한 요청 시 실행됨
- 서버에 요청 전달
- 서버에서 응답 받아서 Claude Code에 반환
"""

import sys
import json
import urllib.request
import urllib.error
import time

SERVER_URL = "http://localhost:8765"


def main():
    # stdin에서 Claude Code 요청 읽기
    input_data = sys.stdin.read()

    try:
        request = json.loads(input_data)
    except json.JSONDecodeError:
        # 파싱 실패 시 거부
        output_deny("JSON 파싱 실패")
        return

    tool_name = request.get("tool_name", "unknown")
    tool_input = request.get("tool_input", {})
    session_id = request.get("session_id", "")

    # 서버에 권한 요청 전달
    payload = json.dumps({
        "request_id": f"{session_id}_{time.time()}",
        "tool_name": tool_name,
        "tool_input": tool_input
    }).encode('utf-8')

    try:
        req = urllib.request.Request(
            SERVER_URL,
            data=payload,
            headers={'Content-Type': 'application/json'}
        )

        with urllib.request.urlopen(req, timeout=58) as response:
            result = json.loads(response.read().decode('utf-8'))

            # 서버 응답 받은 후
            with open("c:/GitHub/AI-driven-work/claude-remote/pc/debug.log", "a") as f:
                f.write(f"서버 응답: {result}\n")
    
            decision = result.get("decision", "deny")

            if decision == "allow":
                with open("c:/GitHub/AI-driven-work/claude-remote/pc/debug.log", "a") as f:
                    f.write("output_allow 호출 전\n")
                output_allow()
                with open("c:/GitHub/AI-driven-work/claude-remote/pc/debug.log", "a") as f:
                    f.write("output_allow 호출 후\n")


    except urllib.error.URLError as e:
        # 서버 연결 실패 시 → VS Code 다이얼로그로 폴백
        output_ask()
    except Exception as e:
        output_ask()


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
                "message": message if message else "앱에서 거부됨"
            }
        }
    }
    print(json.dumps(output))


def output_ask():
    """VS Code 다이얼로그로 폴백 - 아무것도 출력 안 함"""
    pass


if __name__ == "__main__":
    main()
