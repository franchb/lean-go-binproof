import Lake
open Lake DSL

package «binproof» where
  -- LNSym silences this linter package-wide too; our proofs reuse its simp sets.
  leanOptions := #[⟨`linter.unusedSimpArgs, false⟩]

-- Pinned LNSym commit (Apache-2.0). Only the modules imported below are built.
require «lnsym» from git "https://github.com/leanprover/LNSym" @ "9dbef107d4ffc5d1e9b0816c5b3f70d97c4de57e"

@[default_target]
lean_lib «BinProof» where
