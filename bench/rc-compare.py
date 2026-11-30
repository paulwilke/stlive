"""Release candidate (pure Pharo) against the stlive in use, on Pharo 14 and Pharo 13 work images.

Every round runs both CLIs once per command, alternating which goes first, against the same work image, so load
drift hits both alike. Outputs are compared too (same image, so they must be equal byte for byte).
Usage: python3 -I bench/rc-compare.py [ROUNDS] [HEAVY_ROUNDS]
Env: OLD (default ref/stlive-rust, the Rust reference of tools/build-reference.sh), RC (default ~/.stl/bin/stl), HOME13 (default ~/.stlive), HOME14 (required:
an STLIVE_HOME whose default template is Pharo 14), BENCH_DIR (state dir, default ./.stlive-bench).
"""
import os, re, subprocess, sys, time, statistics, json

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OLD = os.environ.get("OLD", os.path.join(ROOT, "ref", "stlive-rust"))
RC = os.environ.get("RC", os.path.expanduser("~/.stl/bin/stl"))
rc_home = os.path.dirname(os.path.dirname(RC))
homes = {14: os.environ["HOME14"], 13: os.environ.get("HOME13", os.path.expanduser("~/.stlive"))}
bench_dir = os.path.abspath(os.environ.get("BENCH_DIR", ".stlive-bench"))
rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 100
heavy = int(sys.argv[2]) if len(sys.argv) > 2 else 5
CLIS = {"0.10.0": OLD, "RC": RC}

def env_for(v):
    return dict(os.environ, STLIVE_HOME=homes[v], STLIVE_DIR=bench_dir, STL_HOME=rc_home)

def run(argv, env, check=True):
    t = time.perf_counter()
    p = subprocess.run(argv, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return (time.perf_counter() - t) * 1000, p

VOLATILE = re.compile(rb'("(?:uptime_seconds|duration_ms|elapsed_ms|time_ms|ms)"\s*:\s*)[0-9.]+')
def norm(o):
    return (o[0], VOLATILE.sub(rb'\1N', o[1]), o[2])

def stats(ts):
    t = sorted(ts)
    return statistics.median(t), t[max(0, int(len(t) * 0.95) - 1)], t[0]

LIGHT = [
    ("ping", ["ping"]),
    ("eval '3 + 4'", ["eval", "3 + 4"]),
    ("status", ["status"]),
    ("method show", ["method", "show", "OrderedCollection>>addLast:"]),
    ("class show", ["class", "show", "OrderedCollection"]),
    ("find senders", ["find", "senders", "addLast:"]),
    ("test list", ["test", "list", "OrderedCollectionTest"]),
    ("changes list", ["changes", "list"]),
]

report = []
os.makedirs(bench_dir, exist_ok=True)
for v in (14, 13):
    env = env_for(v)
    inst = f"bench{v}"
    run([OLD, "-i", inst, "stop", "--force"], env)
    dt, p = run([OLD, "-i", inst, "start", "--pharo", str(v)], env)
    if p.returncode != 0:
        print("cannot start", inst, p.stdout[:300], p.stderr[:300]); sys.exit(1)
    pharo = json.loads(run([OLD, "-i", inst, "status"], env)[1].stdout)["result"]["pharo"]
    rows = []
    # light commands, interleaved
    for label, args in LIGHT:
        argv = {n: [c, "-i", inst] + args for n, c in CLIS.items()}
        for n in CLIS: run(argv[n], env)  # warm up (RC: control image start, server upgrade)
        times = {n: [] for n in CLIS}; diffs = 0
        for r in range(rounds):
            order = list(CLIS) if r % 2 == 0 else list(reversed(CLIS))
            outs = {}
            for n in order:
                dt, p = run(argv[n], env)
                times[n].append(dt); outs[n] = (p.returncode, p.stdout, p.stderr)
            if norm(outs["0.10.0"]) != norm(outs["RC"]): diffs += 1
        rows.append((label, {n: stats(times[n]) for n in CLIS}, diffs, rounds))
    # heavy commands, a few rounds each
    def heavy_row(label, make_argv, after=None):
        times = {n: [] for n in CLIS}; fails = {n: 0 for n in CLIS}
        for r in range(heavy):
            order = list(CLIS) if r % 2 == 0 else list(reversed(CLIS))
            for n in order:
                dt, p = run(make_argv(n), env)
                times[n].append(dt); fails[n] += p.returncode != 0
                if after: after(n)
        rows.append((label, {n: stats(times[n]) for n in CLIS}, sum(fails.values()), heavy * 2))
    heavy_row("test run OrderedCollectionTest", lambda n: [CLIS[n], "-i", inst, "test", "run", "OrderedCollectionTest"])
    heavy_row("run --eval (temporary image)", lambda n: [CLIS[n], "run", "--pharo", str(v), "--eval", "3 + 4"])
    heavy_row("start + stop of an instance",
              lambda n: ["/bin/sh", "-c", f'"$0" -i st{v}-{n.replace(".", "")} start --pharo {v} >/dev/null && "$0" -i st{v}-{n.replace(".", "")} stop --force', CLIS[n]])
    report.append((v, pharo, rows))
    run([OLD, "-i", inst, "stop", "--force"], env)

# cold start of the RC's control image (the Rust CLI has none)
env = env_for(14)
cold = []
for r in range(heavy):
    run([RC, "ctl", "stop"], env); time.sleep(0.5)
    dt, p = run([RC, "ctl", "status"], env); cold.append(dt)
rss = subprocess.run(["/bin/sh", "-c", "ps -axo rss,command | grep '[c]ontrol.image' | grep -F \"$0\" | awk '{s+=$1} END {print s/1024}'", rc_home],
                     capture_output=True, text=True).stdout.strip()

out = [f"# RC vs stlive 0.10.0  (load {os.getloadavg()[0]:.1f}, {rounds} rounds light, {heavy} rounds heavy)\n"]
for v, pharo, rows in report:
    out.append(f"\n## Pharo {v} work image ({pharo})\n\n| Command | 0.10.0 p50 | RC p50 | RC/0.10.0 | 0.10.0 p95 | RC p95 | output differs / failures |\n|---|---|---|---|---|---|---|")
    for label, s, bad, n in rows:
        o, c = s["0.10.0"], s["RC"]
        out.append(f"| {label} | {o[0]:.1f} ms | {c[0]:.1f} ms | {c[0] / o[0]:.2f} | {o[1]:.1f} ms | {c[1]:.1f} ms | {bad} of {n} |")
p50, p95, mn = stats(cold)
out.append(f"\nRC control image cold start (first command, `ctl status`): p50 {p50:.0f} ms, max {max(cold):.0f} ms, min {mn:.0f} ms. Control image RSS: {rss} MB.\n")
text = "\n".join(out)
print(text)
