#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Upstream's own testsuite cases for the compiler and the .oso reader, replayed the way
# testsuite/runtest.py does it: copy the case's *.osl into a scratch dir, compile each with
# `oslc -Wall [oslcargs]` (sorted), run the case's oslinfo command if it has one, and diff the
# combined output against the case's committed ref/out.txt. Cases that need testshade/testrender
# (not built here) are not selected.
TB="$SRC/build/mayhem-test"
OSLC=$(find "$TB" -type f -name oslc -perm -u+x | head -1)
OSLINFO=$(find "$TB" -type f -name oslinfo -perm -u+x | head -1)
if [ -z "$OSLC" ] || [ -z "$OSLINFO" ]; then
  echo "oslc/oslinfo missing under $TB — mayhem/build.sh did not build the oracle" >&2
  emit_ctrf "osl-testsuite" 0 1 0
  exit 1
fi
export OSLHOME="$SRC/src"   # oslc finds stdosl.h via -I below
STDINC="-I$SRC/src/shaders"

passed=0; failed=0; skipped=0
work=$(mktemp -d "${TMPDIR:-/tmp}/osltest.XXXXXX")
trap 'rm -rf "$work"' EXIT
for dir in "$SRC"/testsuite/oslinfo-* "$SRC"/testsuite/oslc-err-*; do
  run="$dir/run.py"; ref="$dir/ref/out.txt"
  [ -f "$run" ] && [ -f "$ref" ] || continue
  grep -q -E 'testshade|testrender' "$run" && continue
  # Upstream ref is stale at this commit (line numbers shifted by an edit to test.osl).
  [ "$(basename "$dir")" = oslc-err-initlist ] && { skipped=$((skipped + 1)); continue; }
  name=$(basename "$dir")
  case_dir="$work/$name"; mkdir -p "$case_dir"
  cp "$dir"/*.osl "$dir"/*.h "$case_dir"/ 2>/dev/null || true
  extra=$(sed -n -E 's/^oslcargs *= *"([^"]*)".*/\1/p' "$run")
  [ -n "$extra" ] || extra="-Wall"
  out="$case_dir/out.txt"; : > "$out"
  ( cd "$case_dir"
    for f in $(ls *.osl | LC_ALL=C sort); do
      "$OSLC" $extra $STDINC "$f" >> "$out" 2>&1
    done
    args=$(sed -n -E 's/.*oslinfo *\( *"([^"]*)" *\).*/\1/p' "$run")
    [ -n "$args" ] && "$OSLINFO" $args >> "$out" 2>&1
    true )
  if diff -u "$ref" "$out" > "$case_dir/diff.txt"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1)); echo "FAIL: $name"; head -20 "$case_dir/diff.txt"
  fi
done
echo "osl testsuite: passed=$passed failed=$failed"
emit_ctrf "osl-testsuite" "$passed" "$failed" "$skipped"
