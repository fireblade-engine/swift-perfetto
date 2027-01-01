#!/usr/bin/env bash
# Linux family: see Scripts/compile.sh and Scripts/package-tools.sh.
set -euo pipefail
bash Scripts/compile.sh linux
bash Scripts/package-tools.sh linux
