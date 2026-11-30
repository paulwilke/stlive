# A fake work image for differential tests: listens on 127.0.0.1, writes STATE_DIR/NAME.port.json and answers every
# request with the bytes of ANSWER_FILE (read anew for each connection), then closes.
# MODE (third argument): answer (default), reset (read the request, then close with RST),
# resetpartial (send the answer, then RST), silent (close without answering).
# Usage: python3 -I fakeimage.py STATE_DIR NAME ANSWER_FILE [MODE]
import json, os, socket, struct, sys
state, name, answer_file = sys.argv[1:4]
mode = sys.argv[4] if len(sys.argv) > 4 else "answer"
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", 0))
s.listen(16)
with open(os.path.join(state, name + ".port.json"), "w") as f:
    json.dump({"port": s.getsockname()[1], "epoch": "fake-" + name}, f)
print(os.getpid(), flush=True)
while True:
    c, _ = s.accept()
    try:
        c.settimeout(5)
        data = b""
        while not data.endswith(b"\n"):
            chunk = c.recv(65536)
            if not chunk:
                break
            data += chunk
        if mode in ("answer", "resetpartial"):
            with open(answer_file, "rb") as f:
                c.sendall(f.read())
        if mode in ("reset", "resetpartial"):
            c.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
        c.close()
    except Exception:
        try:
            c.close()
        except Exception:
            pass
