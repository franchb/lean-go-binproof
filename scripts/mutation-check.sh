#!/usr/bin/env bash
# Sanity check that the Enabled proof is not vacuous: each mutation below must make
# the build FAIL. Runs in a scratch copy that reuses the built LNSym packages.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-2}"
SCRATCH="$(mktemp -d)"; trap 'rm -rf "$SCRATCH"' EXIT
mutate() { # description file sed-expression
  rm -rf "$SCRATCH/lean"; mkdir -p "$SCRATCH/lean/.lake"
  cp -r "$ROOT/lean/BinProof" "$ROOT/lean/BinProof.lean" "$ROOT/lean/lakefile.lean" \
    "$ROOT/lean/lean-toolchain" "$ROOT/lean/lake-manifest.json" "$SCRATCH/lean/"
  ln -s "$ROOT/lean/.lake/packages" "$SCRATCH/lean/.lake/packages"
  sed -i "$3" "$SCRATCH/lean/$2"
  cmp -s "$ROOT/lean/$2" "$SCRATCH/lean/$2" && { echo "FAIL: mutation '$1' did not apply"; exit 1; }
  if (cd "$SCRATCH/lean" && lake build BinProof.ReleaseEnabled > /dev/null 2>&1); then
    echo "FAIL: proof still builds after mutation: $1"; exit 1
  fi
  echo "ok  rejected: $1"
}
mutate "ORR \$1 at 0x1030 replaced by MOV ZR (returns false)" \
  BinProof/ReleaseEnabled.lean 's/(0x1030#64, 0xb24003e0#32)/(0x1030#64, 0xaa1f03e0#32)/'
mutate "CMPW \$4 at 0x1028 replaced by CMPW \$3" \
  BinProof/ReleaseEnabled.lean 's/(0x1028#64, 0x7100103f#32)/(0x1028#64, 0x71000c3f#32)/'
mutate "spec table: BuildOnly x ReopenBuildApproveSecurity flipped to false" \
  BinProof/ReleaseSpec.lean 's/| 2, 4 => true/| 2, 4 => false/'
echo "mutation checks passed"
