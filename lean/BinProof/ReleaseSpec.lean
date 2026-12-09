/-!
# Spec table for `Release.enabled` (lean-go-fsm `examples/release`)

This file has **no imports**, so the same bytes compile under both toolchains:
* Lean v4.35.0 here, next to LNSym, where the machine-code theorem uses it;
* Lean v4.36.0 inside a pinned lean-go-fsm checkout, where `bridge/ReleaseBridge.lean`
  proves `Release.enabled s e = enabledTag s.ctorIdx e.ctorIdx` for all `s e`.
`scripts/check-bridge.sh` copies this exact file into that checkout and checks it.

Constructor indices (= the `tag` byte lean-go stores in the Go structs):
* State: 0 SecurityOnly, 1 Published, 2 BuildOnly, 3 Waiting
* Event: 0 ApproveBuild, 1 ApproveSecurity, 2 ApproveBoth,
  3 ApproveBuildReopenSecurity, 4 ReopenBuildApproveSecurity
-/

namespace BinProof.Release

/-- `Release.enabled`, written out on constructor indices. Out-of-range indices
return `false`; the machine-code theorem only covers valid tags. -/
def enabledTag : Nat → Nat → Bool
  -- SecurityOnly: build approval still possible, security already approved
  | 0, 0 => true  | 0, 1 => false | 0, 2 => true  | 0, 3 => true  | 0, 4 => false
  -- Published: final, nothing is enabled
  | 1, _ => false
  -- BuildOnly
  | 2, 0 => false | 2, 1 => true  | 2, 2 => true  | 2, 3 => false | 2, 4 => true
  -- Waiting: every observation has a transition
  | 3, 0 => true  | 3, 1 => true  | 3, 2 => true  | 3, 3 => true  | 3, 4 => true
  | _, _ => false

/-- `Release.stepResult`, written out on constructor indices: the next state's index
and the emitted actions' indices in order. Action: 0 BuildApproved, 1 BuildReopened,
2 SecurityApproved, 3 SecurityReopened, 4 Publish. Only the *statement* of the
StepResult machine-code theorem uses this (its proof is `sorry`, see
`BinProof/ReleaseStepResult.lean`). -/
def stepResultTag : Nat → Nat → Nat × List Nat
  | 0, 0 => (1, [0, 4]) | 0, 1 => (0, [])     | 0, 2 => (1, [0, 4])
  | 0, 3 => (2, [0, 3]) | 0, 4 => (0, [])
  | 1, _ => (1, [])
  | 2, 0 => (2, [])     | 2, 1 => (1, [2, 4]) | 2, 2 => (1, [2, 4])
  | 2, 3 => (2, [])     | 2, 4 => (0, [1, 2])
  | 3, 0 => (2, [0])    | 3, 1 => (0, [2])    | 3, 2 => (1, [0, 2, 4])
  | 3, 3 => (2, [0])    | 3, 4 => (0, [2])
  | st, _ => (st, [])

end BinProof.Release
