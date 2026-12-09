#!/usr/bin/env python3
"""Regenerate lean/BinProof/ReleaseStepResult.lean from the linked-harness listing."""
import pathlib, re
ROOT = pathlib.Path(__file__).resolve().parent.parent
rows = []
for line in (ROOT / "machine-code" / "release.StepResult.objdump.txt").read_text().splitlines():
    if line.startswith("  functions.go"):
        f = [x for x in line.split("\t") if x != ""]
        rows.append((int(f[1], 16), f[2], f[3].strip()))
words = [l.strip() for l in (ROOT / "machine-code" / "release.StepResult.words").read_text().splitlines()
         if not l.startswith("sha256")]
assert [w for _, w, _ in rows] == words, "objdump listing and .words disagree"
prog = []
for i, (addr, w, asm) in enumerate(rows):
    lead = "  [" if i == 0 else "   "
    sep = "," if i < len(rows) - 1 else "]"
    prog.append(f"{lead}(0x{addr:x}#64, 0x{w}#32){sep}  -- {asm}")
tmpl = (ROOT / "scripts" / "ReleaseStepResult.template.lean").read_text()
out = tmpl.replace("@PROGRAM@", "\n".join(prog)).replace("@ENTRY@", f"0x{rows[0][0]:x}#64")
(ROOT / "lean" / "BinProof" / "ReleaseStepResult.lean").write_text(out)
print(f"{len(rows)} words at 0x{rows[0][0]:x}")
