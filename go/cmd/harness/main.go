// Command harness links the verified functions (and StepResult, whose proof is open) into a real linux/arm64
// executable. Taking their addresses keeps out-of-line copies in the binary even
// where calls are inlined; scripts/check-machine-code.sh extracts those copies and
// compares them byte for byte with the words the Lean proofs are about.
package main

import (
	"fmt"
	"os"

	clamp "github.com/franchb/lean-go-binproof/go/clamp"
	release "github.com/franchb/lean-go-binproof/go/release"
)

var (
	keepClamp   = clamp.Clamp
	keepEnabled = release.Enabled
	keepStep    = release.StepResult
)

func main() {
	fmt.Println(keepClamp(uint64(len(os.Args))*10, 15))
	fmt.Println(keepEnabled(release.StateWaiting(), release.EventApproveBoth()))
	fmt.Println(keepStep(release.StateWaiting(), release.EventApproveBoth()).State)
}
