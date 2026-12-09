#!/usr/bin/env bash
# Bridge from the Lean theorems to real bytes:
#  1. the vendored Go in go/ is byte-identical to the generated files upstream at the
#     pinned lean-go / lean-go-fsm commits;
#  2. a fresh linux/arm64 build (pinned Go, flags below) of a real executable contains
#     exactly the committed instruction words for each symbol (machine-code/*.words);
#  3. the words inside the Lean `program` definitions are those same words, and the
#     generated proof file is up to date with its generator;
#  4. inside the pinned lean-go-fsm module itself, the public wrapper
#     machine.Enabled built with inlining of the native package disabled calls an
#     out-of-line native.Enabled whose bytes are again the committed words.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
source PINS
export GOTOOLCHAIN="$GO_VERSION" GOFLAGS=-mod=mod
unset GOOS GOARCH
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

go version | grep -q "$GO_VERSION " || fail "need $GO_VERSION, have $(go version)"

# 1. vendored generated sources == upstream
raw() { curl -fsSL --retry 5 --retry-all-errors "https://raw.githubusercontent.com/franchb/$1/$2/$3"; }
for f in functions.go native.go types.go; do
  raw lean-go "$LEAN_GO_COMMIT" "examples/proofs/clamp/clampnative/$f" > "$TMP/u"
  cmp -s "$TMP/u" "go/clamp/$f" || fail "go/clamp/$f differs from lean-go@$LEAN_GO_COMMIT"
  raw lean-go-fsm "$LEAN_GO_FSM_COMMIT" "examples/release/machine/internal/native/$f" > "$TMP/u"
  cmp -s "$TMP/u" "go/release/$f" || fail "go/release/$f differs from lean-go-fsm@$LEAN_GO_FSM_COMMIT"
done
echo "ok  vendored Go == upstream generated files"

# 2. fresh build of a real executable, compare symbol bytes
( cd go && CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -buildvcs=false -o "$TMP/harness" ./cmd/harness )
( cd go && go build -o "$TMP/symbytes" ./cmd/symbytes )
check_sym() { # symbol wordsfile
  "$TMP/symbytes" "$TMP/harness" "$1" > "$TMP/got"
  diff -u "$2" "$TMP/got" > /dev/null || { diff -u "$2" "$TMP/got" | head -20 || true; fail "$1 bytes changed"; }
  echo "ok  $1  $(tail -1 "$TMP/got")"
}
P=github.com/franchb/lean-go-binproof/go
check_sym "$P/clamp.Clamp"        machine-code/clamp.Clamp.words
check_sym "$P/release.Enabled"    machine-code/release.Enabled.words
check_sym "$P/release.StepResult" machine-code/release.StepResult.words

# 3. Lean program words == committed words; generated proof is fresh
lean_words() { grep -oE '0x[0-9a-f]{8}#32' "$1" | sed 's/^0x//; s/#32$//'; }
diff <(lean_words lean/BinProof/Clamp.lean) <(grep -v sha256 machine-code/clamp.Clamp.words) \
  || fail "Clamp.lean program != clamp.Clamp.words"
diff <(lean_words lean/BinProof/ReleaseEnabled.lean) <(grep -v sha256 machine-code/release.Enabled.words) \
  || fail "ReleaseEnabled.lean program != release.Enabled.words"
diff <(lean_words lean/BinProof/ReleaseStepResult.lean) <(grep -v sha256 machine-code/release.StepResult.words) \
  || fail "ReleaseStepResult.lean program != release.StepResult.words"
diff <(awk '/^  functions.go/{print $3}' machine-code/release.Enabled.objdump.txt) \
     <(grep -v sha256 machine-code/release.Enabled.words) || fail "objdump listing != words"
cp lean/BinProof/ReleaseEnabled.lean "$TMP/before.lean"
python3 scripts/gen_enabled_proof.py > /dev/null
cmp -s "$TMP/before.lean" lean/BinProof/ReleaseEnabled.lean || fail "ReleaseEnabled.lean is stale; re-run the generator"
cp lean/BinProof/Coverage.lean "$TMP/before.lean"
python3 scripts/gen_coverage.py > /dev/null
cmp -s "$TMP/before.lean" lean/BinProof/Coverage.lean || fail "Coverage.lean is stale; re-run scripts/gen_coverage.py"
cp lean/BinProof/ReleaseStepResult.lean "$TMP/before.lean"
python3 scripts/gen_stepresult.py > /dev/null
cmp -s "$TMP/before.lean" lean/BinProof/ReleaseStepResult.lean || fail "ReleaseStepResult.lean is stale; re-run scripts/gen_stepresult.py"
echo "ok  Lean program words == committed words; generated proof is fresh"

# 4. upstream module: public wrapper -> out-of-line native.Enabled, same bytes
UP="$TMP/lean-go-fsm"
git clone --quiet https://github.com/franchb/lean-go-fsm.git "$UP"
git -C "$UP" checkout --quiet "$LEAN_GO_FSM_COMMIT"
mkdir -p "$UP/examples/release/binproofharness"
cat > "$UP/examples/release/binproofharness/main.go" <<'GO'
package main

import (
	"fmt"

	release "github.com/franchb/lean-go-fsm/examples/release/machine"
)

func main() {
	fmt.Println(release.Enabled(release.StateWaiting(), release.EventApproveBoth()))
}
GO
NATIVE=github.com/franchb/lean-go-fsm/examples/release/machine/internal/native
( cd "$UP" && CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -buildvcs=false \
    -gcflags="$NATIVE=-l" -o "$TMP/upstream" ./examples/release/binproofharness )
"$TMP/symbytes" "$TMP/upstream" "$NATIVE.Enabled" > "$TMP/got"
diff -u machine-code/release.Enabled.words "$TMP/got" > /dev/null || fail "upstream native.Enabled bytes differ"
# The wrapper machine.Enabled is itself inlined into main; what matters is that the
# caller reaches native.Enabled by a CALL rather than an inlined copy.
go tool objdump -s 'main.main$' "$TMP/upstream" | grep -q "CALL $NATIVE.Enabled(SB)" \
  || fail "main.main does not CALL the out-of-line native.Enabled"
if go tool objdump -s 'main.main$' "$TMP/upstream" | grep -q "release/machine/internal/native/functions.go"; then
  fail "native.Enabled was inlined into main.main"
fi
echo "ok  upstream lean-go-fsm build (-gcflags=$NATIVE=-l): caller CALLs native.Enabled, bytes match"
echo "machine code checks passed"
