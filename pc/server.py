"""
Claude Code Permission Server
- 앱과 WebSocket 연결
- Hook에서 권한 요청 받음
- 앱에 알림 전송
- 앱에서 응답 받아서 Hook에 반환
"""

import asyncio
import json
import websockets
from aiohttp import web
import time
import socket


def get_local_ip():
    """로컬 IP 주소 가져오기"""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(('8.8.8.8', 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except:
        return '127.0.0.1'

# 연결된 앱 클라이언트
connected_app = None

# 권한 요청 대기열
pending_requests = {}


class PermissionRequest:
    def __init__(self, request_id, tool_name, tool_input):
        self.request_id = request_id
        self.tool_name = tool_name
        self.tool_input = tool_input
        self.response = None
        self.event = asyncio.Event()


async def handle_app_connection(websocket):
    global connected_app
    connected_app = websocket
    print("[서버] 앱 연결됨")

    try:
        async for message in websocket:
            data = json.loads(message)
            print(f"[서버] 앱에서 응답 받음: {data}")

            request_id = data.get("request_id")
            if request_id and request_id in pending_requests:
                req = pending_requests[request_id]
                req.response = data.get("decision", "deny")
                req.event.set()

    except websockets.exceptions.ConnectionClosed:
        print("[서버] 앱 연결 끊김")
    finally:
        connected_app = None


async def send_permission_request(request_id, tool_name, tool_input):
    global connected_app

    if connected_app is None:
        print("[서버] 앱이 연결되어 있지 않음 - 자동 거부")
        return "deny"

    req = PermissionRequest(request_id, tool_name, tool_input)
    pending_requests[request_id] = req

    message = json.dumps({
        "type": "permission_request",
        "request_id": request_id,
        "tool_name": tool_name,
        "tool_input": tool_input
    })

    try:
        await connected_app.send(message)
        print(f"[서버] 앱에 알림 전송: {tool_name}")

        try:
            await asyncio.wait_for(req.event.wait(), timeout=55)
            print(f"[서버] 응답 받음: {req.response}")
            return req.response
        except asyncio.TimeoutError:
            print("[서버] 응답 타임아웃 - 자동 거부")
            return "deny"

    except Exception as e:
        print(f"[서버] 전송 오류: {e}")
        return "deny"
    finally:
        if request_id in pending_requests:
            del pending_requests[request_id]


async def handle_hook_request(request):
    data = await request.json()

    tool_name = data.get("tool_name", "unknown")
    tool_input = data.get("tool_input", {})
    request_id = data.get("request_id", str(time.time()))

    print(f"[서버] Hook 요청 받음: {tool_name}")

    decision = await send_permission_request(request_id, tool_name, tool_input)

    return web.json_response({"decision": decision})


async def handle_app_response(request):
    """앱 백그라운드에서 HTTP로 응답 받기"""
    data = await request.json()
    print(f"[서버] 앱 HTTP 응답 받음: {data}")

    request_id = data.get("request_id")
    decision = data.get("decision", "deny")

    if request_id and request_id in pending_requests:
        req = pending_requests[request_id]
        req.response = decision
        req.event.set()
        return web.json_response({"status": "ok"})

    return web.json_response({"status": "not_found"}, status=404)


async def main():
    app = web.Application()
    app.router.add_post('/', handle_hook_request)
    app.router.add_post('/response', handle_app_response)

    runner = web.AppRunner(app)
    await runner.setup()
    # HTTP 서버를 0.0.0.0으로 열어서 앱에서도 접근 가능하게
    http_site = web.TCPSite(runner, '0.0.0.0', 8765)
    await http_site.start()
    print("[서버] HTTP 서버 시작: 0.0.0.0:8765")

    print("[서버] WebSocket 서버 시작: 0.0.0.0:8766")
    async with websockets.serve(handle_app_connection, "0.0.0.0", 8766):
        await asyncio.Future()


if __name__ == "__main__":
    local_ip = get_local_ip()
    print("=" * 50)
    print("Claude Code Permission Server")
    print("=" * 50)
    print(f"앱에서 연결할 주소: {local_ip}:8766")
    print("=" * 50)
    asyncio.run(main())
