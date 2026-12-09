/-- **Main theorem.** For every ABI-conforming entry state (PC at the function, the
program loaded, SP 16-byte aligned, low byte of R0 = a valid `State` tag, low byte of
R1 = a valid `Event` tag, arbitrary upper bits and arbitrary everything else), running
the machine code until `RET` returns `Release.enabled` (as `BinProof.Release.enabledTag`
on constructor indices) in R0, and preserves the ABI-reserved state. -/
theorem enabled_correct (st ev : Nat) (hst : st < 4) (hev : ev < 5) (s0 : ArmState)
    (h_pc : read_pc s0 = 0x1000#64)
    (h_program : s0.program = program)
    (h_sp_aligned : CheckSPAlignment s0)
    (h_err : read_err s0 = StateError.None)
    (h_x0 : (r (StateField.GPR 0#5) s0).setWidth 8 = BitVec.ofNat 8 st)
    (h_x1 : (r (StateField.GPR 1#5) s0).setWidth 8 = BitVec.ofNat 8 ev) :
    Post s0 (run (steps st ev) s0)
      (if BinProof.Release.enabledTag st ev then 1#64 else 0#64) := by
  have hst' : st = 0 ∨ st = 1 ∨ st = 2 ∨ st = 3 := by omega
  have hev' : ev = 0 ∨ ev = 1 ∨ ev = 2 ∨ ev = 3 ∨ ev = 4 := by omega
  rcases hst' with rfl | rfl | rfl | rfl <;> rcases hev' with rfl | rfl | rfl | rfl | rfl
@DISPATCH@

#print axioms enabled_correct

end BinProof.ReleaseEnabled
