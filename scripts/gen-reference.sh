#!/bin/bash
# Regenerates docs/commands.md from the CLI's own help text.
# Uses the stlive named by STLIVE_BIN, else the one on PATH:
#   STLIVE_BIN=~/.stl/bin/stlive ./scripts/gen-reference.sh
set -euo pipefail
cd "$(dirname "$0")/.."
S=${STLIVE_BIN:-$(command -v stlive || true)}
if [ -z "$S" ] || [ ! -x "$S" ]; then
  echo "No stlive found: install it, or set STLIVE_BIN to its path" >&2
  exit 1
fi
{ echo "# Command reference"; echo; echo "Generated from \`stlive --help\` (\`scripts/gen-reference.sh\`). Most request commands print JSON unless \`--text\` is given. \`run\` prints the program result; \`changes watch\` streams JSON lines; help/version print text."; echo; echo '[Documentation home](../README.md#documentation) · [Getting started](getting-started.md) · [Output and exit codes](operations.md#output-and-exit-codes)'; echo; echo '```'; "$S" --help; echo '```'
for c in init attach run drift start stop status ping instances eval obj find class method changes test package debug image save load ui open-ui raw; do
  echo; echo "## \`stlive $c\`"; echo; echo '```'; "$S" $c --help 2>&1; echo '```'
  for sub in $("$S" $c --help 2>/dev/null | awk '/^Commands:/{f=1;next} /^Options:/{f=0} f&&NF{print $1}' | grep -v '^help$'); do
    echo; echo "### \`stlive $c $sub\`"; echo; echo '```'; "$S" $c $sub --help 2>&1; echo '```'; done
done; } > docs/commands.md
