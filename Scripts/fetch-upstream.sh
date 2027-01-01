#!/usr/bin/env bash
# Puts the C library of the Perfetto release pinned in upstream.json into .upstream/src: one header and one source
# file. They exist only as a release file, not in Perfetto's git tree.
set -euo pipefail
rm -rf .upstream
bash Scripts/fetch-release-file.sh "$(jq -r .file upstream.json | tr -d '\r')" .upstream/src
