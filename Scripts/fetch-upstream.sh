#!/usr/bin/env bash
# Downloads the C library of the Perfetto release pinned in upstream.json into .upstream/src: one header and one source
# file. They exist only as a release file, not in Perfetto's git tree. The file must have the pinned SHA-256.
set -euo pipefail
pin() { jq -r ".$1" upstream.json | tr -d '\r'; }
repository=$(pin repository) tag=$(pin tag) file=$(pin file) expected=$(pin sha256)
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

rm -rf .upstream && mkdir -p .upstream/src
curl -fsSL --retry 5 --retry-all-errors -o ".upstream/$file" "$repository/releases/download/$tag/$file"
actual=$(sha256 ".upstream/$file")
[ "$actual" = "$expected" ] || { echo "error: $file of $tag has the SHA-256 $actual, upstream.json pins $expected" >&2; exit 1; }
(cd .upstream/src && cmake -E tar xf "../$file")
