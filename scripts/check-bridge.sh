#!/usr/bin/env bash
# Check that lean/BinProof/ReleaseSpec.lean (the table the arm64 theorem uses) equals
# the real Release.enabled from a pinned lean-go-fsm checkout, under lean-go-fsm's own
# Lean toolchain (v4.36.0). Usage: scripts/check-bridge.sh [workdir]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/PINS"
WORK="${1:-$ROOT/.work/lean-go-fsm}"
if [ ! -d "$WORK/.git" ]; then
  git clone --quiet https://github.com/franchb/lean-go-fsm.git "$WORK"
fi
git -C "$WORK" fetch --quiet origin "$LEAN_GO_FSM_COMMIT" || true
git -C "$WORK" checkout --quiet --force "$LEAN_GO_FSM_COMMIT"
git -C "$WORK" clean -fdq -e .lake
mkdir -p "$WORK/binproof-bridge/BinProof"
cp "$ROOT/lean/BinProof/ReleaseSpec.lean" "$WORK/binproof-bridge/BinProof/ReleaseSpec.lean"
cp "$ROOT/bridge/ReleaseBridge.lean" "$WORK/binproof-bridge/ReleaseBridge.lean"
cmp "$ROOT/lean/BinProof/ReleaseSpec.lean" "$WORK/binproof-bridge/BinProof/ReleaseSpec.lean"
cat >> "$WORK/lakefile.toml" <<'TOML'

[[lean_lib]]
name = "BinProofBridge"
srcDir = "binproof-bridge"
roots = ["BinProof.ReleaseSpec", "ReleaseBridge"]
TOML
cd "$WORK"
export LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-2}"
out="$(lake build BinProofBridge 2>&1)" || { echo "$out"; exit 1; }
echo "$out" | grep -E "axioms" || true
if echo "$out" | grep -q sorryAx; then echo "bridge uses sorry" >&2; exit 1; fi
git checkout --quiet lakefile.toml
echo "bridge OK: Release.enabled = BinProof.Release.enabledTag (lean-go-fsm $LEAN_GO_FSM_COMMIT)"
