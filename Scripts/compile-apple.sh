#!/usr/bin/env bash
# Apple family: see Scripts/compile.sh and Scripts/package-tools.sh.
set -euo pipefail
bash Scripts/compile.sh apple
bash Scripts/package-tools.sh apple
