#!/usr/bin/env python3
"""가짜 클라이언트 두 개로 실행 중인 호스트의 메시지 처리와 한도를 확인한다.

사용: python3 scripts/fake-clients.py [port]   (기본 47621)

A는 이 python 프로세스가, B는 /usr/bin/nc가 소켓을 가진다. 서명이 달라 등록 키가 다르므로
두 연결이 서로를 끊지 않는다. 호스트가 보내는 줄은 모두 출력하고, 마지막에 실패 수를 알린다.
허용 창과 토큰(FEAT-003)이 없는 호스트 기준이다.
"""
import base64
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


def handshake(client):
    client.send(type="hello", v=0, sdk="fake/0", nonce=base64.b64encode(os.urandom(16)).decode())
    lines = client.recv(1.5)
    types = [m.get("type") for m in lines]
    check(types[:2] == ["welcome", "ready"] and lines[0].get("status") == "known", f"{client.name} 연결")


def main():
    a, _sock = connect_a()
    b, proc = connect_b()
    handshake(a)
    handshake(b)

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
