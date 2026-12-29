#!/bin/bash
# progress.sh <log>: keep a build's output in the log and print how far it is: every 20th source
# file with the time since the start, and what went wrong.
set -o pipefail
tee "$1" | awk '
  BEGIN { srand(); start = srand() }
  function at() { srand(); return sprintf("%3d min", (srand() - start) / 60) }
  /^SwiftCompile normal [a-z0-9_]+ \// && !seen[$4]++ && ++files % 20 == 0 {
    name = $4; sub(/.*\//, "", name); print at() "  " files " files, now " name; fflush()
  }
  /(^|[ :])error:|^Stack dump:|While (running|emitting|evaluating)|^\*\* BUILD/ { print at() "  " substr($0, 1, 300); fflush() }
'
