#!/usr/bin/env bash
# Downloads one file of the Perfetto release pinned in upstream.json and unpacks it. It must have the pinned SHA-256.
#   usage: fetch-release-file.sh <file>.zip <folder>
set -euo pipefail
file="${1:?usage: fetch-release-file.sh <file>.zip <folder>}" folder="${2:?usage: fetch-release-file.sh <file>.zip <folder>}"
read -r repository tag expected < <(jq -r --arg file "$file" '., .tools[] | select(.file == $file) | "\(.repository) \(.tag) \(.sha256)"' upstream.json | tr -d '\r')
[ "$(jq '[., .source, .tools[]] | map(.tag) | unique | length' upstream.json | tr -d '\r')" = 1 ] || { echo "error: the files in upstream.json are of different Perfetto releases" >&2; exit 1; }
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

mkdir -p .upstream "$folder"
curl -fsSL --retry 5 --retry-all-errors -o ".upstream/$file" "$repository/releases/download/$tag/$file"
actual=$(sha256 ".upstream/$file")
[ "$actual" = "$expected" ] || { echo "error: $file of $tag has the SHA-256 $actual, upstream.json pins $expected" >&2; exit 1; }
archive="$PWD/.upstream/$file"
(cd "$folder" && cmake -E tar xf "$archive")
