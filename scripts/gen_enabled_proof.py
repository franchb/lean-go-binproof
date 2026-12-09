#!/usr/bin/env python3
"""Generate lean/BinProof/ReleaseEnabled.lean from the committed objdump listing.

The script contains a tiny *untrusted* simulator for the handful of arm64 instructions
Go emitted for Release.Enabled. It is only used to pick the path length for each
(state tag, event tag) case and to emit proof steps. Lean re-decodes the raw
instruction words with LNSym and checks every step, so a bug here can make a proof
fail, never make a wrong proof pass.
"""
import json, re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
LISTING = ROOT / "machine-code" / "release.Enabled.objdump.txt"
OUT = ROOT / "lean" / "BinProof" / "ReleaseEnabled.lean"
BASE = 0x1000

# Lean-side table, indexed by constructor index. Must match lean-go-fsm's
# Release.enabled; checked by bridge/ReleaseBridge.lean against the real definition.
N_STATES, N_EVENTS = 4, 5


def parse():
    insts = []
    for line in LISTING.read_text().splitlines():
        if not line.startswith("  functions.go"):
            continue
        f = [x for x in line.split("\t") if x != ""]
        insts.append((f[2], f[3].strip()))
    return insts


def simulate(insts, st, ev):
    """Return list of (step_index, pc, asm, info) along the path, and the result."""
    regs = {0: st, 1: ev}  # only the low byte matters; tracked as concrete tag
    lowonly = {0: True, 1: True}  # register still holds the raw (unmasked) arg
    flags = None
    pc = BASE
    path = []
    while True:
        enc, asm = insts[(pc - BASE) // 4]
        path.append((pc, enc, asm))
        m = re.match(r"UBFX \$0, R(\d+), \$8, R(\d+)", asm)
        if m:
            regs[int(m[2])] = regs[int(m[1])]; lowonly[int(m[2])] = False
            pc += 4; continue
        m = re.match(r"CB(N?)ZW R(\d+), (-?\d+)\(PC\)", asm)
        if m:
            v = regs[int(m[2])]; assert not lowonly[int(m[2])]
            taken = (v != 0) if m[1] == "N" else (v == 0)
            pc = pc + 4 * int(m[3]) if taken else pc + 4; continue
        m = re.match(r"CMPW \$(\d+), R(\d+)", asm)
        if m:
            a, b = regs[int(m[2])], int(m[1]); assert not lowonly[int(m[2])]
            flags = dict(Z=int(a == b), C=int(a >= b)); pc += 4; continue
        m = re.match(r"B(HI|EQ|NE) (-?\d+)\(PC\)", asm)
        if m:
            c = m[1]
            taken = {"HI": flags["C"] == 1 and flags["Z"] == 0,
                     "EQ": flags["Z"] == 1, "NE": flags["Z"] == 0}[c]
            pc = pc + 4 * int(m[2]) if taken else pc + 4; continue
        if asm == "MOVD ZR, R0":
            regs[0] = 0; pc += 4; continue
        if asm == "ORR $1, ZR, R0":
            regs[0] = 1; pc += 4; continue
        if asm == "RET":
            return path, regs[0]
        raise SystemExit(f"unsupported instruction {asm!r}")


def emit_case(insts, st, ev):
    path, result = simulate(insts, st, ev)
    n = len(path)
    L = []
    L.append(f"theorem case_{st}_{ev} (s0 sf : ArmState)")
    L.append("    (h_pc : read_pc s0 = 0x1000#64)")
    L.append("    (h_program : s0.program = program)")
    L.append("    (h_sp_aligned : CheckSPAlignment s0)")
    L.append("    (h_err : read_err s0 = StateError.None)")
    L.append(f"    (h_x0 : (r (StateField.GPR 0#5) s0).setWidth 8 = {st}#8)")
    L.append(f"    (h_x1 : (r (StateField.GPR 1#5) s0).setWidth 8 = {ev}#8)")
    L.append(f"    (h_run : sf = run {n} s0) :")
    L.append(f"    Post s0 sf {result}#64 := by")
    L.append("  simp only [Post]")
    L.append("  simp_all only [state_simp_rules, -h_run]")
    # register provenance: reg -> (step that last wrote it via UBFX, source reg)
    written = {}
    batch = 0
    # flags: step that set them, register compared
    cmp_info = None

    def chain(reg, frm, to):
        """rw-list rewriting r (GPR reg) s_frm down to s_to through non_effects."""
        return [f"h_s{k}_non_effects _ (by decide)" for k in range(frm, to, -1)]

    def reg_fact(reg, at_state, name):
        # value of `reg` in state s_at_state, which was last written by UBFX at step u
        u, src = written[reg]
        rws = chain(reg, at_state, u) + [f"h_s{u}_x{reg}"] + chain(src, u - 1, 0) + \
            ["BinProof.ubfx_low_byte", f"h_x{src}"]
        val = st if src == 0 else ev
        sname = f"s{at_state}"
        L.append(f"  have {name} : r (StateField.GPR {reg}#5) {sname} = {val}#64 := by")
        L.append(f"    rw [{', '.join(rws)}]; rfl")

    def flush():
        nonlocal batch
        if batch:
            L.append(f"  sym_n {batch}")
            batch = 0

    for j, (pc, enc, asm) in enumerate(path, start=1):
        m_ubfx = re.match(r"UBFX \$0, R(\d+), \$8, R(\d+)", asm)
        m_cb = re.match(r"CB(N?)ZW R(\d+)", asm)
        m_cmp = re.match(r"CMPW \$(\d+), R(\d+)", asm)
        m_b = re.match(r"B(HI|EQ|NE) ", asm)
        if m_ubfx:
            written[int(m_ubfx[2])] = (j, int(m_ubfx[1])); batch += 1
        elif m_cb:
            batch += 1; flush()
            reg = int(m_cb[2])
            reg_fact(reg, j - 1, f"hr{j}")
            L.append(f"  rw [hr{j}] at h_s{j}_pc")
            L.append(f"  simp (config := {{decide := true}}) only [↓reduceIte] at h_s{j}_pc")
        elif m_cmp:
            batch += 1; cmp_info = (j, int(m_cmp[2]))
        elif m_b:
            flush()
            cj, creg = cmp_info
            assert cj == j - 1
            reg_fact(creg, cj - 1, f"hr{j}")
            p = j - 1
            L.append(f"  have hC{j} : r (StateField.FLAG PFlag.C) s{p} = _ := h_s{p}_flagC")
            L.append(f"  have hZ{j} : r (StateField.FLAG PFlag.Z) s{p} = _ := h_s{p}_flagZ")
            L.append(f"  rw [hr{j}] at hC{j} hZ{j}")
            L.append(f"  have hstep{j} := program.stepi_eq_0x{pc:x} h_s{p}_program h_s{p}_pc h_s{p}_err")
            used = f"hC{j}, hZ{j}" if m_b[1] == "HI" else f"hZ{j}"
            L.append(f"  simp (config := {{decide := true}}) only [{used}, ↓reduceIte] at hstep{j}")
            L.append(f"  rw [show run {n - j + 1} s{p} = run {n - j} (stepi s{p}) from rfl, hstep{j}] at h_run")
            T = path[j][0]
            L += [
              f"  generalize h_step_{j} : w StateField.PC ({T:#x}#64) s{p} = s{j} at h_run",
              f"  have h_s{j}_pc : r StateField.PC s{j} = {T:#x}#64 := by rw [← h_step_{j}, r_of_w_same]",
              f"  have h_s{j}_err : r StateField.ERR s{j} = StateError.None := by",
              f"    rw [← h_step_{j}, r_of_w_different (by decide)]; exact h_s{p}_err",
              f"  have h_s{j}_program : s{j}.program = program := by",
              f"    rw [← h_step_{j}, w_program]; exact h_s{p}_program",
              f"  have h_s{j}_sp_aligned : CheckSPAlignment s{j} := by",
              f"    rw [← h_step_{j}]; exact CheckSPAlignment_w_of_ne_sp_of (by decide) h_s{p}_sp_aligned",
              f"  have h_s{j}_non_effects : ∀ (f : StateField), ¬f ∈ [StateField.PC] → r f s{j} = r f s{p} := by",
              f"    intro f hf; rw [← h_step_{j}]; exact r_of_w_different (by simpa using hf)",
              f"  have h_s{j}_memory_effects : s{j}.mem = s{p}.mem := by rw [← h_step_{j}, ArmState.mem_w_eq_mem]",
              f"  clear hstep{j} hC{j} hZ{j} hr{j}",
            ]
        else:
            batch += 1
    flush()
    # sym_n aggregates the effects of the states it created after the last
    # point where we stepped in (branch fix-up); walk the remaining frame facts back to s0.
    manual = [j for j, (_, _, a) in enumerate(path, start=1)
              if re.match(r"B(HI|EQ|NE) |CBN?ZW ", a)]
    if manual:
        last = manual[-1]
        hyps = [f"h_s{k}_non_effects" for k in range(last, 0, -1)] + \
               [f"h_s{k}_memory_effects" for k in range(last, 0, -1)]
        L.append("  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;>")
        L.append("    simp (disch := decide) only")
        L.append("      [" + ", ".join(hyps) + "]")
    L.append("")
    return "\n".join(L), n, result


def main():
    insts = parse()
    prog = []
    for i, (enc, asm) in enumerate(insts):
        sep = "," if i < len(insts) - 1 else "]"
        lead = "  [" if i == 0 else "   "
        prog.append(f"{lead}(0x{BASE + 4 * i:x}#64, 0x{enc}#32){sep}  -- {asm}")
    cases, steps, table = [], {}, {}
    for st in range(N_STATES):
        for ev in range(N_EVENTS):
            txt, n, res = emit_case(insts, st, ev)
            cases.append(txt); steps[(st, ev)] = n; table[(st, ev)] = res
    hdr = (ROOT / "scripts" / "ReleaseEnabled.header.lean").read_text()
    steps_fn = "\n".join(f"  | {st}, {ev} => {steps[(st, ev)]}" for st in range(N_STATES) for ev in range(N_EVENTS))
    dispatch = "\n".join(
        f"  · exact case_{st}_{ev} s0 _ h_pc h_program h_sp_aligned h_err h_x0 h_x1 rfl"
        for st in range(N_STATES) for ev in range(N_EVENTS))
    body = hdr.replace("@PROGRAM@", "\n".join(prog)).replace("@STEPS@", steps_fn)
    body += "\n".join(cases)
    body += (ROOT / "scripts" / "ReleaseEnabled.footer.lean").read_text().replace("@DISPATCH@", dispatch)
    OUT.write_text(body)
    json.dump({f"{st},{ev}": {"steps": steps[(st, ev)], "x0": table[(st, ev)]} for (st, ev) in steps},
              open(ROOT / "machine-code" / "release.Enabled.paths.json", "w"), indent=1, sort_keys=True)
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
