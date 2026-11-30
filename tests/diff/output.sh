#!/bin/bash
# Output and transport, compared with the Rust CLI: serde's re-serialisation of a work image's answer (escapes,
# numbers), transport failures (cut-off answers, resets), port files, `raw` (parse_kv, changes.show diff), the
# call log of clone/export, and serde_json's error messages for broken answers (fuzzed with a fake work image).
# FUZZ=0 skips the long fuzz part (every cut-off position of an answer).
. "$(dirname "$0")/lib.sh"
FAKE=$TESTS/fakeimage.py
_fakes=()
_stop_fakes() { for p in "${_fakes[@]}"; do kill "$p" 2>/dev/null; done; _fakes=(); }
trap '_stop_fakes; _cleanup' EXIT

# start_fake NAME ANSWER_FILE [MODE]: a fake work image in $STLIVE_DIR answering with the bytes of ANSWER_FILE
start_fake() {
  rm -f "$STLIVE_DIR/$1.port.json"
  python3 -I "$FAKE" "$STLIVE_DIR" "$1" "$2" "${3:-answer}" >/dev/null & _fakes+=($!)
  for _ in $(seq 50); do [ -s "$STLIVE_DIR/$1.port.json" ] && return; sleep 0.05; done
  echo "fake image $1 did not start"; exit 1
}

# same_raw NAME: the last two outputs are byte-identical before normalisation
same_raw() { check "$1" cmp -s "$_tmp/r.out.raw" "$_tmp/l.out.raw"; }

# both_log ARGS...: like `both`, and the --log lines agree (apart from ts and duration_ms), or both wrote none
both_log() {
  local name="${NAME:-log: $*}"
  rm -f "$_tmp/r.log" "$_tmp/l.log"
  _run r "$R" --log "$_tmp/r.log" "$@"; _run l "$L" --log "$_tmp/l.log" "$@"
  local lr ll
  lr=$([ -f "$_tmp/r.log" ] && python3 -I -c 'import json,sys
for l in open(sys.argv[1]): d=json.loads(l); d.pop("ts"); d.pop("duration_ms"); print(json.dumps(d))' "$_tmp/r.log" || echo NOLOG)
  ll=$([ -f "$_tmp/l.log" ] && python3 -I -c 'import json,sys
for l in open(sys.argv[1]): d=json.loads(l); d.pop("ts"); d.pop("duration_ms"); print(json.dumps(d))' "$_tmp/l.log" || echo NOLOG)
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc" && [ "$lr" = "$ll" ]; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -6; echo "log rust: $lr"; echo "log stl:  $ll")"; fi
}

A=$_tmp/answer
answer() { printf '%s' "$1" > "$A"; }

# --- findings 0/21: escapes of the work image's answer, fast path and parsed path --------------------------------
start_rust_instance fo1
for e in '(String with: Character escape) , ''[31mred''' \
         '(String with: (Character value: 127) with: (Character value: 16r85) with: (Character value: 16r9B)) , (String with: (Character value: 11))' \
         'String with: (Character value: 31) with: (Character value: 1) with: (Character value: 16r7F) with: (Character value: 16r80)' \
         '''a/b\c"d'' , (String with: Character tab with: Character lf with: Character cr) , (String with: (Character value: 8) with: (Character value: 12))' \
         '(String with: (Character value: 16r2028) with: (Character value: 16rFEFF) with: (Character value: 16r1F600)) , ''é'''; do
  NAME="escapes: eval $e" both -i fo1 eval "$e"; same_raw "escapes, raw bytes: $e"
  NAME="escapes --log: $e" both_log -i fo1 eval "$e"; same_raw "escapes --log, raw bytes: $e"
  NAME="escapes --pretty: $e" both -i fo1 --pretty eval "$e"
done
NAME="escapes in Transcript output" both -i fo1 eval 'Transcript show: (String with: Character escape with: (Character value: 127)); flush. 1'

# --- finding 11: transport failures ---------------------------------------------------------------------------
answer '{"ok":'; start_fake fot1 "$A"
both -i fot1 ping; both_log -i fot1 ping
answer '{"ok":true,"result":"pong"}'; start_fake fot2 "$A"
NAME="complete answer without LF" both -i fot2 ping; both_log -i fot2 ping
start_fake fot3 "$A" reset
NAME="reset before any answer" both -i fot3 ping; both_log -i fot3 ping
answer '{"ok":'; start_fake fot4 "$A" resetpartial
NAME="reset after part of an answer" both -i fot4 ping
start_fake fot5 "$A" silent
NAME="closed without an answer" both -i fot5 ping; both_log -i fot5 ping
_stop_fakes

# --- findings 12/49: port files --------------------------------------------------------------------------------
P=$STLIVE_DIR/fop.port.json
for content in '{"port":"x"}' '{"port":1}x' '{"port":65537}' '[1]' '{}' '{"port":-1}' '{"port":1.0}' '{"port":1e3}' \
               '{"port":18446744073709551617}' 'null' ' {"port":1} ' '{"port":1,"port":"x"}' '{"port":0}'; do
  printf '%s' "$content" > "$P"
  NAME="port file $content" both -i fop ping
  NAME="port file $content --log" both_log -i fop ping
done
printf '\xef\xbb\xbf{"port":1}' > "$P"; NAME="port file with BOM" both -i fop ping
printf '{"port":1,"x":"\xff"}' > "$P"; NAME="port file not UTF-8" both -i fop ping
rm -f "$P"
SD=$_tmp/sd; mkdir -p "$SD"
echo '{}' > "$SD/fos.port.json"; echo $$ > "$SD/fos.pid"
NAME="start with a port file without a port" both --state-dir "$SD" -i fos start
echo "+$$" > "$SD/fos.pid"; echo '{"port":1}' > "$SD/fos.port.json"
NAME="pid file +N" both --state-dir "$SD" instances
printf ' %s\n' "$$" > "$SD/fos.pid"; NAME="pid file with spaces" both --state-dir "$SD" instances
printf '\xd9\xa1' > "$SD/fos.pid"; NAME="pid file with an Arabic digit" both --state-dir "$SD" instances
echo 99999999999 > "$SD/fos.pid"; NAME="pid file beyond i32" both --state-dir "$SD" instances

# --- finding 22: raw changes.show adds the diff ------------------------------------------------------------------
$R -i fo1 method compile Object 'foOutputX ^ 1' >/dev/null
$R -i fo1 method compile Object 'foOutputX
	^ 2' >/dev/null
last=$($R -i fo1 changes list | json 'd["result"]["changes"][-1]["index"]')
both -i fo1 raw changes.show "index=$last"
both -i fo1 raw changes.show "index=$((last - 1))"
both -i fo1 raw changes.show index=99999
both_log -i fo1 raw changes.show "index=$last"
both -i fo1 --pretty raw changes.show "index=$last"
$R -i fo1 method remove Object foOutputX >/dev/null

# --- finding 26: raw KEY=VALUE as serde_json::from_str reads it --------------------------------------------------
for v in 007 1. 1e2 -0 1E2 1.5e+3 0.1 '٣' '"1+2
"' '"1+	2"' '"aA"' '"\ud800"' '[1,2]' '{"a":1}' ' 3 ' '3 x' 'true' 'nul' '"x"y' 123456789012345678901 -9223372036854775809; do
  NAME="raw eval code=$v" both -i fo1 raw eval "code=$v"
done
NAME="raw: a value that is valid JSON but not code" both -i fo1 raw obj.items ref=obj-1 limit=007

# --- finding 56: clone/export log only answers with ok -----------------------------------------------------------
printf '{"vm":"/nonexistent/vm","image":"%s/foc.image"}' "$_tmp" > "$STLIVE_DIR/foc.config.json"
for a in '{"result":1}' '[]' 'null' '{"ok":false,"error":{"code":"x","message":"y"}}'; do
  answer "$a"; start_fake foc "$A"
  NAME="image clone, answer $a" both_log -i foc image clone foc2
  NAME="image export, answer $a" both_log -i foc image export --force "$_tmp/exp/x.image"
  _stop_fakes
done
rm -f "$STLIVE_DIR/foc.config.json" "$STLIVE_DIR/foc.port.json" "$STLIVE_DIR/foc2.config.json"

# --- serde_json's messages for broken answers (fuzz with a fake work image) ---------------------------------------
CASES=$_tmp/cases; mkdir -p "$CASES"
python3 -I - "$CASES" "${FUZZ:-1}" <<'EOF'
import os, sys
out, full = sys.argv[1], sys.argv[2] != "0"
base = ('{"ok":true,"result":{"completed":true,"mode":"first","value":{"class":"ByteString",'
        '"print":"\'héllo \\"w\\" \\\\ \\n\\t\\u001b[31m € \U0001F600\'","n":[0,-12,3456,true,false,null,{},[]]}},'
        '"epoch":"e1x"}').encode()
cases = []
if full:
    cases += [base[:k] for k in range(1, len(base))]
else:
    cases += [base[:k] for k in (1, 2, 6, 7, 30, 31, 60, 100, len(base) - 2, len(base) - 1)]
cases += [base, base + b"\n", base + b"\r\n", b" \n" + base, base + b" x", base + b"}", base + b",",
          base.replace(b'"mode"', b'"mode" '), base.replace(b'":true', b'":True'), base.replace(b'null', b'nul'),
          base.replace(b'null', b'nulx'), base.replace(b'\\n', b'\\x'), base.replace(b'\\u001b', b'\\u001g'),
          base.replace(b'\\u001b', b'\\ud800'), base.replace(b'\\u001b', b'\\udc00'), base.replace(b'\\u001b', b'\\ud800\\u0041'),
          base.replace(b'\\u001b', b'\\ud800x'), base.replace(b'\\u001b', b'\\u001B'), base.replace(b'\\u001b', b'\\u007F\\u0085\\/'),
          base.replace(b'\\u001b', b'\\ud83d\\ude00'), base.replace(b'\\u001b', b'\x01'), base.replace(b'\\u001b', b'\x7f'),
          base.replace(b'3456', b'01'), base.replace(b'3456', b'1.'), base.replace(b'3456', b'-'), base.replace(b'3456', b'-0'),
          base.replace(b'3456', b'1e'), base.replace(b'3456', b'1e+'), base.replace(b'3456', b'.5'), base.replace(b'3456', b'+1'),
          base.replace(b'3456', b'1.5e999'), base.replace(b'3456', b'1.5e-999'), base.replace(b'3456', b'99999999999999999999999'),
          base.replace(b'3456', b'1e99999999999'), base.replace(b'3456', b'0e99999999999'), base.replace(b'3456', b'2.5'),
          base.replace(b'3456', b'1.0000000000000000000000001'), base.replace(b'3456', b'12345678901234567890123.5e-3'),
          base.replace(b'3456', b'Infinity'), base.replace(b'3456', b'NaN'), base.replace(b',-12', b',,-12'),
          base.replace(b'[]', b'[1,]'), base.replace(b'{}', b'{"a":1,}'), base.replace(b'{}', b'{1:2}'), base.replace(b'{}', b'{"a" 1}'),
          base.replace(b'{}', b'{"a":1 "b":2}'), base.replace(b'[]', b'[1 2]'), base.replace(b'"epoch"', b'epoch'),
          base.replace(b'\xc3\xa9', b'\xff'), base.replace(b'\xc3\xa9', b'\xc3'), base.replace(b'\xc3\xa9', b'\xed\xa0\x80'),
          base.replace(b'\xc3\xa9', b'\xc0\xa9'), b'\xef\xbb\xbf' + base, b'\xff' + base, base.replace(b'"ok":true', b'"ok":true,"ok":false'),
          base.replace(b'"n":', b'"print":'), base.replace(b'"ok":true,', b'') + b'', b'{"result":1,"ok":true}', b'[1,2]', b'"x"',
          b'{"ok":true,"result":{"failed":1}}', b'{"ok":true,"result":{"failed":1.0}}', b'{"ok":true,"result":{"failed":-1}}',
          b'[' * 127 + b']' * 127, b'[' * 128 + b']' * 128, b'{"a":' * 130, b'{"ok":true,"result":' + b'[' * 126 + b']' * 126 + b'}',
          b'{"ok":true,"result":"\\u00e9\\u00E9"}', b'{"ok":true,"r\\u0065sult":1,"result":2}', b'\n\n{"ok":tru',
          b'{\n"ok": tru', b'{"ok":true,\n\n "x": "a\nb"}']
for i, c in enumerate(cases):
    with open(os.path.join(out, "%04d" % i), "wb") as f:
        f.write(c)
EOF
start_fake fofz "$A"
fz_fail=0; fz_n=0
for f in "$CASES"/*; do
  cp "$f" "$A"; fz_n=$((fz_n + 1))
  _run r "$R" -i fofz ping
  _run l "$L" -i fofz ping
  if ! { cmp -s "$_tmp/r.out.raw" "$_tmp/l.out.raw" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; }; then
    fz_fail=$((fz_fail + 1))
    [ $fz_fail -le 10 ] && echo "     fuzz $(basename "$f"): $(head -c 120 "$f" | od -c | head -2 | tr -s ' ')
       rust($(cat "$_tmp/r.rc")): $(head -c 300 "$_tmp/r.out.raw")
       stl ($(cat "$_tmp/l.rc")): $(head -c 300 "$_tmp/l.out.raw")"
  fi
done
check "fuzz: $fz_n broken and odd answers, $fz_fail differ from Rust" [ $fz_fail = 0 ]
for f in "$CASES"/0000 "$CASES"/$(ls "$CASES" | tail -1); do
  cp "$f" "$A"; NAME="fuzz with --log: $(basename "$f")" both_log -i fofz ping
done
_stop_fakes; rm -f "$STLIVE_DIR"/fo[tpcz]*.port.json "$STLIVE_DIR"/fofz.port.json
summary
