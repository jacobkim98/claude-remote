#!/usr/bin/env python3
"""Windows Toast 테스트 스크립트"""

import json
import subprocess
import sys

# 테스트용 권한 요청 데이터
test_request = {
    "tool_name": "Bash",
    "tool_input": {
        "command": "echo 'Hello World'"
    },
    "session_id": "test_session"
}

print("Windows Toast 테스트 시작...")
print(f"요청 내용: {test_request}")
print("-" * 50)

# hook_windows.py 실행
process = subprocess.Popen(
    [sys.executable, "hook_windows.py"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    text=True,
    cwd=r"c:\GitHub\AI-driven-work\claude-remote\windows"
)

stdout, stderr = process.communicate(input=json.dumps(test_request), timeout=60)

print(f"응답: {stdout}")
if stderr:
    print(f"에러: {stderr}")

# 응답 파싱
if stdout.strip():
    try:
        response = json.loads(stdout)
        decision = response.get("hookSpecificOutput", {}).get("decision", {}).get("behavior")
        print(f"\n결과: {decision}")
    except json.JSONDecodeError:
        print("JSON 파싱 실패")
