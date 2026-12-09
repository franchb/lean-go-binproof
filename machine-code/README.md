# Machine code under proof

All files here are produced from `go/` with the pinned toolchain in `../PINS` and are
re-checked by `scripts/check-machine-code.sh`.

## Build

```sh
export GOTOOLCHAIN=go1.27.4
cd go
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -buildvcs=false -o harness ./cmd/harness
go run ./cmd/symbytes harness github.com/franchb/lean-go-binproof/go/release.Enabled
```

* `-buildvcs=false` keeps the VCS stamp out of the binary. Without it the stamp's size
  shifts data addresses, which changes `StepResult`'s ADRP/ADD words (not `Clamp` or
  `Enabled`, which reference no data).
* Default compiler flags: optimizations and inlining on, no `-N`, no `-l`, no
  `//go:nosplit`, no `//go:noinline`. Nothing was changed to make the code easier to
  prove.
* `Clamp` (4 words) and `Enabled` (40 words) are leaf functions with tiny frames, so
  the compiler emitted **no stack-growth prologue** on its own. `StepResult` (240 words)
  has one.
* The `*.words` files are read from the **linked ELF executable** (`cmd/harness`) with
  `debug/elf`, not from the object file, so they are the bytes the loader maps. They
  equal the object-file bytes because `Clamp` and `Enabled` have no relocations.
* The same `Enabled` words come out of a build inside the pinned lean-go-fsm module
  itself, through its public `machine.Enabled` wrapper (check 4 in the script).

| symbol | words | sha256 of bytes |
| --- | --- | --- |
| `clamp.Clamp` | 4 | `727faac4fa343afc62ef71909af4ce500ac67a88dc8dc9af7f35e42ad564d539` |
| `release.Enabled` | 40 | `63b1c734480d6c53111c8e62fb37dfe565ea5260aef74628a1730062f17f9a42` |
| `release.StepResult` | 240 | `3cfce2fc6e44e9466f06376fd8120ae647a6bb6579d2163f9bac9b3986149836` |

## Inlining

`Enabled` is small enough for the Go inliner. In a normal build its callers get an
**inlined copy**, and that copy is not what the theorem is about. To make callers
run the proved out-of-line symbol, build with inlining off *for the generated package
only*:

```sh
go build -gcflags='github.com/franchb/lean-go-fsm/examples/release/machine/internal/native=-l' ...
```

With that flag the package exports no inline bodies, `Enabled`'s own code stays the
same (it calls nothing), and every caller reaches it with a `CALL`. The script checks
all three facts. (A `//go:noinline` emitted by lean-go would do the same thing without a
build flag; see the README's "Next steps".) For `Clamp` the flag would change the
bytes, because `Clamp` itself inlines `cap2`, so the warm-up only covers the
out-of-line symbol from a default build.

## Files

* `*.objdump.txt`: `go tool objdump` of the linked harness. Used for the
  human-readable listings and as input to `scripts/gen_enabled_proof.py`.
* `*.words`: raw little-endian 32-bit words plus `sha256`, from `cmd/symbytes`.
* `release.Enabled.paths.json`: per (state tag, event tag), the number of executed
  instructions and the R0 result, as computed by the generator's untrusted simulator.
  Lean checks each of them.
* `stepresult-coverage.txt`: output of `lean/BinProof/Coverage.lean`: which of
  `StepResult`'s instruction words the pinned LNSym can execute.
