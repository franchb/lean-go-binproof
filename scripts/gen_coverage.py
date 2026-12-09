#!/usr/bin/env python3
"""Regenerate lean/BinProof/Coverage.lean from machine-code/release.StepResult.objdump.txt."""
import pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent
words, seen = [], set()
for line in (ROOT / "machine-code" / "release.StepResult.objdump.txt").read_text().splitlines():
    if not line.startswith("  functions.go"):
        continue
    f = [x for x in line.split("\t") if x != ""]
    w, asm = f[2], f[3].strip().replace('"', "")
    if w not in seen:
        seen.add(w); words.append((w, asm))
body = ",\n".join(f'  (0x{w}#32, "{a}")' for w, a in words)
tmpl = (ROOT / "scripts" / "Coverage.template.lean").read_text()
(ROOT / "lean" / "BinProof" / "Coverage.lean").write_text(tmpl.replace("@WORDS@", body))
print(f"{len(words)} distinct words")
