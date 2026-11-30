#!/bin/bash
# Smoke test of the shared infrastructure: global options, output formats, errors, log.
. "$(dirname "$0")/lib.sh"
start_rust_instance smoke
both -i smoke ping
both -i smoke status --pretty
both -i smoke --text status
both -i smoke raw eval code='3 + 4'
both -i smoke raw eval 'code=(1/0)' no_session=true
both -i nosuch ping
both --state-dir "$STLIVE_DIR" -i smoke ping
both ping -i smoke --pretty
both_exit 2 -i smoke bogus
both_exit 2 -i smoke ping extra
summary
