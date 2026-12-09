import Arm.Exec
import Arm.Util
import Arm.Syntax
import Tactics.Sym
import Tactics.StepThms
import BinProof.Flags

open BitVec ArmState

namespace BinProof.Clamp

/-- Lean spec, restated from lean-go examples/proofs/clamp/source/Clamp/Bounds.lean:
`cap v limit = if v ≤ limit then v else limit` over `UInt64`. -/
def spec (value limit : BitVec 64) : BitVec 64 :=
  if value ≤ limit then value else limit

/-- Machine code of `clamp.Clamp` from `go/clamp`, GOARCH=arm64, go1.27.4.
Offsets are relative to the symbol; we load it at 0x1000. -/
def program : Program :=
  def_program
  [(0x1000#64, 0xd503201f#32),  -- NOOP (inline mark)
   (0x1004#64, 0xeb00003f#32),  -- CMP R0, R1     (cmp x1, x0)
   (0x1008#64, 0x9a812000#32),  -- CSEL HS, R0, R1, R0 (csel x0, x0, x1, hs)
   (0x100c#64, 0xd65f03c0#32)]  -- RET

#genStepEqTheorems program

/-- Main warm-up theorem. -/
theorem clamp_correct (s0 sf : ArmState)
    (h_pc : read_pc s0 = 0x1000#64)
    (h_program : s0.program = program)
    (h_sp_aligned : CheckSPAlignment s0)
    (h_err : read_err s0 = StateError.None)
    (h_run : sf = run 4 s0) :
    read_err sf = StateError.None ∧
    sf.x0 = spec s0.x0 s0.x1 ∧
    read_pc sf = r (StateField.GPR 30#5) s0 ∧
    -- Go ABIInternal (arm64): SP, the closure-context reg R26, g (R28), FP (R29)
    -- and the link register R30 are preserved; memory is untouched.
    sf.sp = s0.sp ∧
    r (StateField.GPR 26#5) sf = r (StateField.GPR 26#5) s0 ∧
    r (StateField.GPR 28#5) sf = r (StateField.GPR 28#5) s0 ∧
    r (StateField.GPR 29#5) sf = r (StateField.GPR 29#5) s0 ∧
    r (StateField.GPR 30#5) sf = r (StateField.GPR 30#5) s0 ∧
    sf.mem = s0.mem := by
  simp_all only [state_simp_rules, -h_run]
  sym_n 4
  simp only [BinProof.sub_carry, spec]
  by_cases h : r (StateField.GPR 0#5) s0 ≤ r (StateField.GPR 1#5) s0 <;> simp [h]

end BinProof.Clamp

#print axioms BinProof.Clamp.clamp_correct
