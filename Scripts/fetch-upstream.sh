#!/usr/bin/env bash
# Downloads the C library of the Perfetto release pinned in upstream.json into .upstream/src: one header and one source
# file. They exist only as a release file, not in Perfetto's git tree.
set -euo pipefail
repository=$(jq -r .repository upstream.json | tr -d '\r')
tag=$(jq -r .tag upstream.json | tr -d '\r')
file=perfetto-c-sdk-src.zip

rm -rf .upstream && mkdir -p .upstream/src
curl -fsSL --retry 5 --retry-all-errors -o ".upstream/$file" "$repository/releases/download/$tag/$file"
(cd .upstream/src && cmake -E tar xf "../$file")
