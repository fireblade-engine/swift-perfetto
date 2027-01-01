#!/usr/bin/env bash
# Downloads the C library of the Perfetto release pinned in upstream.json into .upstream/src: one header and one source
# file. They exist only as a release file, not in Perfetto's git tree. The file is compared with the SHA-256 that
# GitHub publishes for it.
set -euo pipefail
repository=$(jq -r .repository upstream.json | tr -d '\r')
tag=$(jq -r .tag upstream.json | tr -d '\r')
file=perfetto-c-sdk-src.zip
download() { curl -fsSL --retry 5 --retry-all-errors "$@"; }

rm -rf .upstream && mkdir -p .upstream/src
expected=$(download "https://api.github.com/repos/${repository#https://github.com/}/releases/tags/$tag" \
  | jq -r --arg file "$file" '.assets[] | select(.name == $file) | .digest // empty' | tr -d '\r')
[ -n "$expected" ] || { echo "error: GitHub names no checksum for $file of $tag" >&2; exit 1; }
download -o ".upstream/$file" "$repository/releases/download/$tag/$file"
if command -v sha256sum >/dev/null; then actual=$(sha256sum ".upstream/$file"); else actual=$(shasum -a 256 ".upstream/$file"); fi
actual="sha256:${actual%% *}"
[ "$actual" = "$expected" ] || { echo "error: $file has $actual, GitHub names $expected" >&2; exit 1; }
(cd .upstream/src && cmake -E tar xf "../$file")
