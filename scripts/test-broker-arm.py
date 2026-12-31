#!/usr/bin/env python3
"""ARM broker test: run linux/arm64 registree-broker under qemu-aarch64,
hold window-create until an NT answerer seat replies, restart, replay journal.
Membrane only: no guest, no HWND, no pixels. established=false."""
import json, os, socket, subprocess, sys, tempfile, time

BROKER = sys.argv[1]           # arm64 binary
QEMU = sys.argv[2] if len(sys.argv) > 2 else "qemu-aarch64-static"
ADDR = ("127.0.0.1", 47612)

def start(journal):
    p = subprocess.Popen([QEMU, BROKER, "-addr", f"{ADDR[0]}:{ADDR[1]}",
                          "-journal", journal, "-session", "mikal"],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    for _ in range(100):
        if p.poll() is not None:
            raise SystemExit(f"arm broker exited rc={p.returncode}: {p.stdout.read()}")
        try:
            socket.create_connection(ADDR, timeout=0.2).close(); return p
        except OSError:
            time.sleep(0.1)
    raise SystemExit("arm broker never listened")

def conn():
    s = socket.create_connection(ADDR, timeout=10)
    return s, s.makefile("r", encoding="utf-8")

def send(s, f): s.sendall((json.dumps(f) + "\n").encode())
def recv(f):
    line = f.readline(); assert line, "broker closed"; return json.loads(line)

tmp = tempfile.mkdtemp(prefix="registree-arm-")
journal = os.path.join(tmp, "journal.jsonl")
broker = start(journal)
try:
    # NT answerer seat (LiberNT stand-in): hello, then answer window_create_ask
    ans, af = conn()
    send(ans, {"type": "hello", "id": "a1", "role": "nt-answerer", "seat": "libernt"})
    assert recv(af)["type"] == "welcome"
    host, hf = conn()
    send(host, {"type": "hello", "id": "h1", "role": "host", "seat": "plasma-mobile"})
    assert recv(hf)["type"] == "welcome"
    send(host, {"type": "window_create_request", "id": "r1", "window": "w1",
                "class": "Notepad", "title": "Untitled", "app": "notepad.exe"})
    ask = recv(af)
    print("answerer got ask:", json.dumps(ask))
    assert ask["type"] == "window_create_request" and ask["window"] == "w1", ask
    send(ans, {"type": "window_create_answer", "id": ask["id"], "window": "w1",
               "class": "Notepad", "title": "Untitled", "ok": True, "fields": {"answerer": "libernt-arm-test"}})
    got = recv(hf)
    print("host window_create held+answered:", json.dumps(got))
    assert got["ok"] and got["window"] == "w1", got
    host.close(); ans.close()
finally:
    broker.terminate(); broker.wait(timeout=10)

broker = start(journal)  # replay
try:
    s, f = conn()
    send(s, {"type": "hello", "id": "x1", "role": "phone", "seat": "phone"})
    recv(f)
    send(s, {"type": "state_query", "id": "x2"})
    state = recv(f)["state"]
    print("replayed state:", json.dumps(state))
    assert state["windows"]["w1"]["class"] == "Notepad", state
    assert "plasma-mobile" in state["seats"] and "libernt" in state["seats"], state
    s.close()
finally:
    broker.terminate(); broker.wait(timeout=10)

print(f"journal bytes={os.path.getsize(journal)}")
print("REGISTREE ARM BROKER TEST PASS")
