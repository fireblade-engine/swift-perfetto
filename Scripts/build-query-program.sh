#!/usr/bin/env bash
# Builds Perfetto's query program for Linux x86_64 from the source of the pinned release. Google's Linux program stops
# on processors without SSE4.2, AVX2, BMI2 and LZCNT (gn/perfetto.gni turns these on for Linux only); this one doesn't.
# The GN arguments are those of Google's release (infra/luci/recipes/perfetto.py) plus that one switch. The source pins
# its compiler, sysroot and libraries by checksum or commit, so the pinned commit pins them too.
#   usage: build-query-program.sh <output file>
set -euo pipefail
output="${1:?usage: build-query-program.sh <output file>}"
fail() { echo "error: $1" >&2; exit 1; }
read -r repository commit tag < <(jq -r '.source | "\(.repository) \(.commit) \(.tag)"' upstream.json | tr -d '\r')
source=.upstream/perfetto
rm -rf "$source"
git clone --quiet --depth 1 --branch "$tag" "$repository" "$source"
actual=$(git -C "$source" rev-parse HEAD)
[ "$actual" = "$commit" ] || fail "$tag is the commit $actual, upstream.json pins $commit"
message="requires a x86_64 cpu"
grep -q "$message" "$source/src/base/check_cpu_optimizations.cc" ||
  fail "Perfetto's startup check of the processor has another message now; update $0"

(
  cd "$source"
  # Test traces, which the build does not read; install-build-deps would download all of them.
  rm -rf test/data
  python3 tools/install-build-deps --linux-x64 --no-dev-tools
  python3 tools/gn gen out/linux --args="is_clang=true monolithic_binaries=true is_debug=false \
    enable_perfetto_etm_importer=false target_os=\"linux\" target_cpu=\"x64\" \
    sysroot=\"$PWD/buildtools/debian_bullseye_amd64-sysroot\" enable_perfetto_x64_cpu_opt=false"
  python3 tools/ninja -C out/linux trace_processor_shell
)
cp "$source/out/linux/stripped/trace_processor_shell" "$output"
# Perfetto compiles its startup check into the program exactly when it builds for these instructions.
if grep -aq "$message" "$output"; then fail "the built program still needs SSE4.2, AVX2, BMI2 and LZCNT"; fi
