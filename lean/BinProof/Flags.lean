import Arm.Insts.Common

namespace BinProof

open BitVec

theorem setWidth_setWidth_eq_iff (S : BitVec (n + 1)) :
    setWidth (n + 1) (setWidth n S) = S ↔ S.toNat < 2 ^ n := by
  rw [← BitVec.toNat_inj]
  simp only [BitVec.toNat_setWidth, Nat.pow_succ]
  have hS := S.isLt
  have hpow : 0 < 2 ^ n := Nat.two_pow_pos n
  rw [Nat.pow_succ] at hS
  have hm : S.toNat % 2 ^ n < 2 ^ n := Nat.mod_lt _ hpow
  rw [Nat.mod_eq_of_lt (a := S.toNat % 2 ^ n) (by omega)]
  constructor
  · intro h; rw [← h]; exact hm
  · intro h; exact Nat.mod_eq_of_lt h

theorem sub_sum_toNat (x y : BitVec n) :
    ((setWidth (n + 1) x) + (setWidth (n + 1) (~~~y)) + setWidth (n + 1) 1#1).toNat
      = x.toNat + (2 ^ n - 1 - y.toNat) + 1 := by
  have hx := x.isLt
  have hy := y.isLt
  have hpow : 0 < 2 ^ n := Nat.two_pow_pos n
  have hnot : (~~~y).toNat = 2 ^ n - 1 - y.toNat := BitVec.toNat_not
  simp only [BitVec.toNat_add, BitVec.toNat_setWidth, hnot, Nat.pow_succ]
  have h1 : (1#1).toNat = 1 := rfl
  rw [h1, Nat.mod_eq_of_lt (a := x.toNat) (by omega),
    Nat.mod_eq_of_lt (a := 2 ^ n - 1 - y.toNat) (by omega),
    Nat.mod_eq_of_lt (a := 1) (by omega),
    Nat.mod_eq_of_lt (a := x.toNat + (2 ^ n - 1 - y.toNat)) (by omega),
    Nat.mod_eq_of_lt (by omega)]

/-- `CMP x, y` (`SUBS zr, x, y`, i.e. `AddWithCarry x (~~~y) 1`) sets C iff `y ≤ x`
unsigned. Kernel-checked, no `bv_decide`. -/
theorem sub_carry (x y : BitVec n) :
    (AddWithCarry x (~~~y) 1#1).snd.c = if y ≤ x then 1#1 else 0#1 := by
  simp only [AddWithCarry, make_pstate]
  have hx := x.isLt
  have hy := y.isLt
  have hpow : 0 < 2 ^ n := Nat.two_pow_pos n
  have hsum := sub_sum_toNat x y
  have hle : y ≤ x ↔ y.toNat ≤ x.toNat := BitVec.le_def
  by_cases h : y.toNat ≤ x.toNat
  · have hc : ¬ (setWidth (n + 1) (setWidth n
        (setWidth (n + 1) x + setWidth (n + 1) (~~~y) + setWidth (n + 1) 1#1)) =
        setWidth (n + 1) x + setWidth (n + 1) (~~~y) + setWidth (n + 1) 1#1) := by
      rw [setWidth_setWidth_eq_iff, hsum]; omega
    simp only [hc, hle.mpr h, ↓reduceIte]
  · have hc : (setWidth (n + 1) (setWidth n
        (setWidth (n + 1) x + setWidth (n + 1) (~~~y) + setWidth (n + 1) 1#1)) =
        setWidth (n + 1) x + setWidth (n + 1) (~~~y) + setWidth (n + 1) 1#1) := by
      rw [setWidth_setWidth_eq_iff, hsum]; omega
    have hn : ¬ y ≤ x := fun h' => h (hle.mp h')
    simp only [hc, hn, ↓reduceIte]

end BinProof

namespace BinProof
open BitVec

/-- What LNSym's `UBFM xd, xn, #0, #7` (Go: `UBFX $0, Rn, $8, Rd`) evaluates to:
the zero-extended low byte. -/
theorem ubfx_low_byte (x : BitVec 64) :
    rotateRight x 0 &&& 255#64 &&& 255#64 = setWidth 64 (setWidth 8 x) := by
  have hrot : x.rotateRight 0 = x := by
    simp [BitVec.rotateRight, BitVec.rotateRightAux]
  rw [hrot]
  apply BitVec.eq_of_toNat_eq
  have h255 : (255#64).toNat = 2 ^ 8 - 1 := rfl
  simp only [BitVec.toNat_and, h255, BitVec.toNat_setWidth,
    Nat.and_two_pow_sub_one_eq_mod, Nat.mod_mod]
  have : x.toNat % 2 ^ 8 < 2 ^ 64 := by omega
  rw [Nat.mod_eq_of_lt this]

end BinProof
