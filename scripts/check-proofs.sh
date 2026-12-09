#!/usr/bin/env bash
# Build all Lean proofs, then insist on the exact axiom footprint:
#  * clamp_correct and enabled_correct: only Lean's three standard axioms
#    (no sorryAx, no Lean.ofReduceBool / native_decide / bv_decide);
#  * stepResult_nil_paths: the one theorem that is allowed to (and does) use sorry.
# Also re-runs the StepResult coverage probe and compares it with the committed copy.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/lean"
export LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-2}"
start=$(date +%s)
out="$(lake build 2>&1)" || { echo "$out" | grep -vE '^(✔|ℹ|info: \[)' | tail -60; exit 1; }
echo "lake build: $(( $(date +%s) - start ))s"
std="[propext, Classical.choice, Quot.sound]"
expect() { # theorem expected-axioms
  line="$(echo "$out" | grep -F "'$1' depends on axioms" || true)"
  [ -n "$line" ] || { echo "FAIL: no axiom report for $1"; exit 1; }
  echo "$line" | grep -qF "depends on axioms: $2" || { echo "FAIL: $line"; exit 1; }
  echo "ok  $1: $2"
}
expect BinProof.Clamp.clamp_correct "$std"
expect BinProof.ReleaseEnabled.enabled_correct "$std"
expect BinProof.ReleaseStepResult.stepResult_nil_paths "[propext, sorryAx, Classical.choice, Quot.sound]"
n_sorry=$(grep -rnE --include='*.lean' '^\s+sorry\b|:= sorry|by sorry' BinProof | grep -vc 'ReleaseStepResult.lean' || true)
[ "$n_sorry" = 0 ] || { echo "FAIL: sorry outside ReleaseStepResult.lean"; exit 1; }
lake env lean BinProof/Coverage.lean > "$ROOT/.coverage.now" 2>&1
diff -u "$ROOT/machine-code/stepresult-coverage.txt" "$ROOT/.coverage.now" && rm -f "$ROOT/.coverage.now"
echo "ok  StepResult coverage probe unchanged"
