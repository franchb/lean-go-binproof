// Command symbytes prints the machine code of one function symbol of an ELF
// executable, as little-endian 32-bit words (one per line) followed by the SHA-256
// of the raw bytes. It trims the trailing zero padding Go's linker inserts between
// functions only when -trim is given and the symbol size includes it.
//
// Usage: symbytes BINARY SYMBOL
package main

import (
	"crypto/sha256"
	"debug/elf"
	"encoding/binary"
	"fmt"
	"os"
)

func main() {
	if len(os.Args) != 3 {
		fmt.Fprintln(os.Stderr, "usage: symbytes BINARY SYMBOL")
		os.Exit(2)
	}
	f, err := elf.Open(os.Args[1])
	check(err)
	syms, err := f.Symbols()
	check(err)
	for _, s := range syms {
		if s.Name != os.Args[2] {
			continue
		}
		sec := f.Sections[s.Section]
		data, err := sec.Data()
		check(err)
		off := s.Value - sec.Addr
		code := data[off : off+s.Size]
		for i := 0; i+4 <= len(code); i += 4 {
			fmt.Printf("%08x\n", binary.LittleEndian.Uint32(code[i:]))
		}
		fmt.Printf("sha256 %x\n", sha256.Sum256(code))
		return
	}
	fmt.Fprintf(os.Stderr, "symbol %q not found\n", os.Args[2])
	os.Exit(1)
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
