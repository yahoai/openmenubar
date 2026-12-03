#!/usr/bin/env python3
"""가짜 클라이언트 두 개로 실행 중인 호스트의 메시지 처리와 한도를 확인한다.

사용: python3 scripts/fake-clients.py [port]   (기본 47621)

A는 이 python 프로세스가, B는 /usr/bin/nc가 소켓을 가진다. 서명이 달라 등록 키가 다르므로
두 연결이 서로를 끊지 않는다. 호스트가 보내는 줄은 모두 출력하고, 마지막에 실패 수를 알린다.

인증(PROTOCOL.md 6): 처음이면 호스트가 pending을 보내고 줄에 허용 말풍선을 띄운다. 사람이 허용을
누르면 받은 토큰을 ~/.cache/openmenubar-fake-clients/<번들 ID>.token 에 두고, 다음부터는 HMAC으로 붙는다.
호스트 설정에서 지웠으면 토큰 파일도 지우거나, 다시 허용을 누르면 된다.
"""
import base64
import hashlib
import hmac
import json
import os
import select
import socket
import struct
import subprocess
import sys
import time
import zlib

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 47621
TOKENS = os.path.expanduser("~/.cache/openmenubar-fake-clients")
ALLOW_WAIT = 60
failures = 0


def png(width, height, noise=False):
    """RGBA PNG. noise=True면 압축이 안 돼서 크기가 커진다."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    rows = b"".join(
        b"\0" + (os.urandom(width * 4) if noise else b"\0\0\0\xff" * width) for _ in range(height)
    )
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    raw = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
    return base64.b64encode(raw).decode()


class Client:
    def __init__(self, name, fd, write):
        self.name, self.fd, self.write, self.buf = name, fd, write, b""

    def send(self, **msg):
        line = json.dumps(msg)
        print(f"{self.name} -> {line if len(line) < 120 else line[:117] + '...'}")
        self.write((line + "\n").encode())

    def recv(self, wait=0.4):
        """wait 동안 들어온 줄을 모두 읽는다."""
        end, lines = time.time() + wait, []
        while (left := end - time.time()) > 0:
            if select.select([self.fd], [], [], left)[0]:
                data = os.read(self.fd, 65536)
                if not data:
                    break
                self.buf += data
        while b"\n" in self.buf:
            line, self.buf = self.buf.split(b"\n", 1)
            msg = json.loads(line)
            print(f"{self.name} <- {json.dumps(msg)}")
            lines.append(msg)
        return lines


def check(ok, label):
    global failures
    failures += 0 if ok else 1
    print(f"{'ok  ' if ok else 'FAIL'} {label}")


def codes(lines):
    return [m.get("code") for m in lines if m.get("type") == "error"]


def connect_a():
    sock = socket.create_connection(("127.0.0.1", PORT))
    return Client("A", sock.fileno(), sock.sendall), sock


def connect_b():
    proc = subprocess.Popen(["/usr/bin/nc", "127.0.0.1", str(PORT)], stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    def write(data):
        proc.stdin.write(data)
        proc.stdin.flush()

    return Client("B", proc.stdout.fileno(), write), proc


def wait_for(client, kind, seconds):
    """kind가 올 때까지 기다린다. 그 사이 받은 줄을 모두 돌려준다."""
    end, lines = time.time() + seconds, []
    while time.time() < end and kind not in [m.get("type") for m in lines]:
        lines += client.recv(0.5)
    return lines


def proof(token, label, first, second):
    return base64.b64encode(hmac.new(token, label + first + second, hashlib.sha256).digest()).decode()


def handshake(client):
    nonce = os.urandom(16)
    client.send(type="hello", v=1, sdk="fake/0", nonce=base64.b64encode(nonce).decode())
    welcome = next((m for m in wait_for(client, "welcome", 2) if m.get("type") == "welcome"), {})
    status = welcome.get("status")
    path = os.path.join(TOKENS, (welcome.get("app") or {}).get("bundleId", client.name) + ".token")
    if status == "pending":
        print(f"\n>>> OMB 줄에서 {client.name}({welcome['app']['name']}) 허용을 눌러 주세요 ({ALLOW_WAIT}초)\n")
        lines = wait_for(client, "ready", ALLOW_WAIT)
        token = next((m["token"] for m in lines if m.get("type") == "registered"), None)
        if token:
            os.makedirs(TOKENS, exist_ok=True)
            with open(path, "w") as file:
                file.write(token)
        check(token is not None and "ready" in [m.get("type") for m in lines], f"{client.name} 등록")
    elif status == "known" and os.path.exists(path):
        with open(path) as file:
            token = base64.b64decode(file.read())
        host_nonce = base64.b64decode(welcome["nonce"])
        expected = proof(token, b"host", nonce, host_nonce)
        check(hmac.compare_digest(welcome["proof"], expected), f"{client.name} 호스트 proof")
        client.send(type="auth", proof=proof(token, b"app", host_nonce, nonce))
        check("ready" in [m.get("type") for m in wait_for(client, "ready", 2)], f"{client.name} 연결")
    else:
        check(False, f"{client.name} 연결 (status {status}, 토큰 파일 {'있음' if os.path.exists(path) else '없음'})")
        sys.exit(1)
    return welcome


def main():
    a, _sock = connect_a()
    b, proc = connect_b()
    welcome = handshake(a)
    handshake(b)
    features = welcome.get("features", [])
    check({"color-icon", "mono-digits", "menu-icon"} <= set(features), f"welcome features {features}")

    a.send(type="set", item="main", icon={"symbol": "bubble.left"}, title="A")
    b.send(type="set", item="main", icon={"symbol": "star"}, title="B")
    check(codes(a.recv()) == [], "set은 error 없음")

    a.send(type="flash", item="main", text="1 new comment")
    check(codes(a.recv()) == [], "flash 받아들임")
    a.send(type="flash", item="main", text="again")
    check(codes(a.recv()) == ["rate"], "10초 안의 두 번째 flash는 rate")
    b.send(type="flash", item="main", text="B flash")
    check(codes(b.recv()) == [], "flash 간격은 앱마다 따로")
    a.send(type="flash", item="ghost", text="x")
    check(codes(a.recv()) == ["unknown-item"], "없는 아이템 flash는 unknown-item")

    a.send(type="attention", item="main")
    check(codes(a.recv()) == [], "attention 받아들임")
    a.send(type="attention", item="main")
    check(codes(a.recv()) == ["rate"], "30초 안의 두 번째 attention은 rate")

    a.send(type="set", item="main", icon={"png": png(16, 16)})
    check(codes(a.recv()) == [], "16x16 PNG는 통과")
    a.send(type="set", item="main", icon={"png": png(60, 60, noise=True)})
    check(codes(a.recv()) == ["icon"], "8 KiB 넘는 PNG는 icon error")
    a.send(type="set", item="main", icon={"png": png(100, 100)})
    check(codes(a.recv()) == ["icon"], "64 px 넘는 PNG는 icon error")
    a.send(type="set", item="main", icon={"png": base64.b64encode(b"not a png").decode()})
    check(codes(a.recv()) == ["icon"], "PNG가 아니면 icon error")

    a.send(type="set", item="main", icon={"png": png(16, 16), "template": False}, title="12:05", monoDigits=True)
    check(codes(a.recv()) == [], "색 아이콘과 monoDigits는 error 없음")
    a.send(type="set", item="main", menu=[{"id": "new", "title": "New", "icon": {"symbol": "plus"}},
                                          {"id": "big", "title": "Big", "icon": {"png": png(100, 100)}}])
    check(codes(a.recv()) == [], "메뉴 아이콘은 error 없음 (한도를 넘는 것은 조용히 빠짐)")

    check("custom" in features, "welcome features에 custom")
    a.send(type="set", item="clock", custom={"width": 72}, icon={"symbol": "clock"}, title="10:42")
    frames = [m for m in a.recv(0.6) if m.get("type") == "frame"]
    rects = frames[-1]["rects"] if frames else []
    check(bool(rects) and rects[0]["w"] == 72 and rects[0]["appearance"] in ("light", "dark"),
          "custom 아이템은 frame을 받음 (너비 72)")
    a.send(type="set", item="clock", custom={"width": 1000})
    frames = [m for m in a.recv(0.6) if m.get("type") == "frame"]
    check(bool(frames) and frames[-1]["rects"] and frames[-1]["rects"][0]["w"] == 400, "custom 너비는 400까지")
    a.send(type="set", item="clock", title="10:43")
    check([m for m in a.recv(0.6) if m.get("type") == "frame"] == [], "칸이 그대로면 frame을 다시 보내지 않음")
    check([m for m in b.recv(0.3) if m.get("type") == "frame"] == [], "custom이 없는 B는 frame을 받지 않음")
    a.send(type="remove", item="clock")
    a.recv(0.3)

    for n in range(30):
        a.send(type="set", item="main", title=f"burst {n}")
    check(codes(a.recv(0.6)) == [], "set 몰아치기는 error 없이 합쳐짐")

    deep = [{"id": f"e{n}", "title": f"Entry {n}", "submenu": [{"id": "s", "title": "Sub", "submenu": [
        {"id": "ss", "title": "Too deep"}]}]} for n in range(80)]
    a.send(type="set", item="main", menu=deep)
    check(codes(a.recv()) == [], "큰 메뉴는 error 없이 잘림")

    for n in range(1, 18):
        a.send(type="set", item=f"i{n}", title=f"item {n}")
        time.sleep(0.01)
    errors = codes(a.recv(0.6))
    check(errors == ["items", "items"], "16개를 넘는 아이템은 items error (main + i1-i15까지만)")

    a.send(type="bogus")
    check(codes(a.recv()) == ["unknown-type"], "모르는 type은 unknown-type")

    a.send(type="remove", item="main")
    check(codes(a.recv()) == [], "remove")

    check(b.recv(0.3) == [], "A의 error는 B로 가지 않음")
    proc.terminate()
    print(f"\n{'모두 통과' if failures == 0 else f'{failures}개 실패'}")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
