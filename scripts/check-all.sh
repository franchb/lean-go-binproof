#!/usr/bin/env bash
# Everything CI runs, in order.
set -euo pipefail
cd "$(dirname "$0")"
./check-machine-code.sh
./check-proofs.sh
./check-bridge.sh
./mutation-check.sh
