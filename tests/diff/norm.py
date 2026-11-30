#!/usr/bin/env python3
"""Normalise one output of stlive (Rust) or stl (control image) for a differential comparison.

Volatile values are replaced by placeholders: image epochs and the ids made from them (sessions, object refs),
uptimes, durations, timestamps. Extra rules come from the environment, NORM_EXTRA: lines 'regex=>replacement'."""
import os, re, sys

text = sys.stdin.read()
epochs = set(re.findall(r'"epoch"\s*:\s*"([0-9a-z]+)"', text)) | set(re.findall(r'epoch: ([0-9a-z]+)', text))
epochs |= set(e for e in os.environ.get("NORM_EPOCHS", "").split() if e)
for e in sorted(epochs, key=len, reverse=True):
    text = re.sub(r'\b' + re.escape(e) + r'-[0-9]+\b', 'ID', text)
    text = re.sub(r'("epoch"\s*:\s*")' + re.escape(e) + '"', r'\1E"', text)
    text = re.sub(r'(epoch: )' + re.escape(e) + r'\b', r'\1E', text)
rules = [
    (r'("(?:uptime_seconds|duration_ms|elapsed_ms|ms|time_ms|millis)"\s*:\s*)[0-9.]+', r'\1N'),
    (r'((?:uptime_seconds|duration_ms|elapsed_ms|time_ms): )[0-9.]+', r'\1N'),
    # Metacello's load times, e.g. '(0 seconds)', '(108 milliseconds)' (Pharo 14 prints them in its notifications)
    (r'\((?:[0-9.]+ (?:milliseconds?|seconds?|minutes?)(?: [0-9.]+ (?:milliseconds?|seconds?))*)\)', '(T)'),
    # the CLI's version line: the Rust reference is 0.10.0, stl is newer
    (r'(?m)^stlive \d+\.\d+\.\d+$', 'stlive VERSION'),
    (r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)?', 'TS'),
]
for line in os.environ.get("NORM_EXTRA", "").splitlines():
    if "=>" in line:
        a, b = line.split("=>", 1)
        rules.append((a, b))
for a, b in rules:
    text = re.sub(a, b, text)
sys.stdout.write(text)
