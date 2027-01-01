#!/usr/bin/env bash
# Fails unless the licenses file covers the viewer of the pinned Perfetto release. A check can't find every library: the ones compiled into
# the query program and the WebAssembly files carry no name. So each release of Perfetto waits until a person has looked at it.
#   usage: check-viewer-licenses.sh <viewer folder> <licenses file> <upstream.json>
set -euo pipefail
viewer=${1:?viewer folder} licenses=${2:?licenses file} upstream=${3:?upstream.json}
fail() { echo "error: $1" >&2; exit 1; }
# grep answers 1 when it finds nothing; any other failure stops the build.
found() { grep "$@" || [ $? = 1 ] || fail "grep can't read the files to check"; }
for file in "$licenses" "$upstream" "$viewer"/*/{frontend,engine}_bundle.js; do
  [ -f "$file" ] && [ -r "$file" ] && [ -s "$file" ] || fail "$file is missing, empty or unreadable"
done
tag=$(found -m1 '"tag"' "$upstream" | cut -d'"' -f4)
[ -n "$tag" ] || fail "$upstream names no tag"
grep -qF "Checked against Perfetto $tag." "$licenses" ||
  fail "check the licenses of the libraries in Perfetto $tag's program and viewer, then name $tag in $licenses"
# The viewer's code names the packages it contains, which covers the larger part of them.
bundles=("$viewer"/*/{frontend,engine}_bundle.js)
named=$(found -ohE 'node_modules/\.pnpm/[^/]+/node_modules/(@[^/]+/)?[^/"'"'"' ]+' "${bundles[@]}" | sed -E 's#.*/node_modules/##')
[ -n "$named" ] || fail "the viewer's code no longer names its packages, so their licenses can't be checked"
# Parts the bundler made itself are named after "\0" instead, and there may be none.
made=$(found -ohE '#region \\0(@[^+ ]+\+)?[^@:/ ]+(@[^/ ]+)?/' "${bundles[@]}" | sed -E 's/#region .0//; s/@[0-9][^/]*//; s#/$##; s#\+#/#')
packages=$(printf '%s\n%s\n' "$named" "$made" | sed '/^$/d' | sort -u)
while read -r package; do
  grep -qxF -- "- $package" "$licenses" || fail "$licenses has no license of $package, which the viewer contains"
done <<<"$packages"
