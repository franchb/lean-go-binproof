import Release
import BinProof.ReleaseSpec

/-!
Built inside a pinned lean-go-fsm checkout (Lean v4.36.0) by `scripts/check-bridge.sh`.
Links the machine-code theorem's spec table to the real `Release.enabled` that
lean-go extracted to Go `Enabled`, and fixes the constructor-index ↔ tag mapping.
-/

/-- The table the arm64 theorem is stated against *is* lean-go-fsm's `Release.enabled`. -/
theorem BinProof.Release.bridge (s : Release.State) (e : Release.Event) :
    Release.enabled s e = BinProof.Release.enabledTag s.ctorIdx e.ctorIdx := by
  cases s <;> cases e <;> rfl

/-- The constructor indices are the tag bytes lean-go writes into the Go structs
(`State{tag: k}`), as listed in the generated `types.go`. -/
example : Release.State.SecurityOnly.ctorIdx = 0 ∧ Release.State.Published.ctorIdx = 1 ∧
    Release.State.BuildOnly.ctorIdx = 2 ∧ Release.State.Waiting.ctorIdx = 3 := ⟨rfl, rfl, rfl, rfl⟩
example : Release.Event.ApproveBuild.ctorIdx = 0 ∧ Release.Event.ApproveSecurity.ctorIdx = 1 ∧
    Release.Event.ApproveBoth.ctorIdx = 2 ∧ Release.Event.ApproveBuildReopenSecurity.ctorIdx = 3 ∧
    Release.Event.ReopenBuildApproveSecurity.ctorIdx = 4 := ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- Constructor indices of an action list, head first. -/
def BinProof.Release.actionIdxs : Release.Actions → List Nat
  | .nil => []
  | .cons a rest => a.ctorIdx :: BinProof.Release.actionIdxs rest

/-- The table the (still `sorry`) StepResult statement uses is `Release.stepResult`. -/
theorem BinProof.Release.bridge_stepResult (s : Release.State) (e : Release.Event) :
    ((Release.stepResult s e).state.ctorIdx,
      BinProof.Release.actionIdxs (Release.stepResult s e).actions) =
    BinProof.Release.stepResultTag s.ctorIdx e.ctorIdx := by
  cases s <;> cases e <;> rfl

#print axioms BinProof.Release.bridge
#print axioms BinProof.Release.bridge_stepResult
