"""Interleaved per-command latency: the Rust reference vs the launchers of the control image, same work image.

Every round runs each variant once, in a rotating order, so load drift hits all variants alike.
Usage: python3 -I bench/compare.py [ROUNDS]   (needs tools/build-dev.sh, tools/build-reference.sh and a running work
image 'difftest1' in .stlive-test, e.g. ref/stlive-rust -i difftest1 start with STLIVE_DIR=.stlive-test)
"""
import os, subprocess, sys, time, statistics

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env = dict(os.environ,
           STL_HOME=os.path.join(root, ".stl-home"),
           STLIVE_DIR=os.path.join(root, ".stlive-test"),
           STLIVE_HOME=os.path.expanduser("~/.stlive"))
code = "3 + 4"
variants = {
    "spawn floor (/usr/bin/true)": ["/usr/bin/true"],
    "Rust reference eval": [os.path.join(root, "ref", "stlive-rust"), "-i", "difftest1", "eval", code],
    "C stl eval (new conn to work image)": [f"{root}/launcher/stl", "-i", "difftest1", "eval", code],
    "bash stl.sh eval (new conn)": ["/bin/bash", f"{root}/launcher/stl.sh", "-i", "difftest1", "eval", code],
    "C stl ctl status (control only)": [f"{root}/launcher/stl", "ctl", "status"],
}
rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 200
names = list(variants)
times = {n: [] for n in names}
# warm up: start everything once
for n in names:
    subprocess.run(variants[n], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for r in range(rounds):
    order = names[r % len(names):] + names[:r % len(names)]
    for n in order:
        t = time.perf_counter()
        p = subprocess.run(variants[n], env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        dt = (time.perf_counter() - t) * 1000
        if p.returncode != 0:
            print("FAILED", n, p.returncode, p.stdout[:200]); sys.exit(1)
        times[n].append(dt)
print(f"load: {os.getloadavg()[0]:.1f} {os.getloadavg()[1]:.1f}  rounds: {rounds}")
for n in names:
    t = sorted(times[n])
    print(f"RESULT {n:40s} p50={statistics.median(t):6.2f} ms  p95={t[int(len(t) * 0.95) - 1]:6.2f} ms  min={t[0]:5.2f}")
