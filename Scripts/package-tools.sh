#!/usr/bin/env bash
# Puts what reads the recordings into build/trace_processor_shell_<Family>/: Perfetto's query program, and its viewer as one
# page that opens without a web server. Both are of the same Perfetto release as the library.
#   usage: package-tools.sh apple|linux|windows   (after compile.sh)
set -euo pipefail
case "${1:?usage: package-tools.sh apple|linux|windows}" in
  apple) out=build/trace_processor_shell_Apple triple=arm64-apple-macosx folder=mac-arm64 program=trace_processor_shell ;;
  linux) out=build/trace_processor_shell_Linux triple=x86_64-unknown-linux-gnu folder=linux-amd64 program=trace_processor_shell ;;
  windows) out=build/trace_processor_shell_Windows triple=x86_64-unknown-windows-msvc folder=windows-amd64 program=trace_processor_shell.exe ;;
  *) echo "unknown family '$1'" >&2; exit 1 ;;
esac
rm -rf "$out"; mkdir -p "$out/$triple" "$out/runtime"
bash Scripts/fetch-release-file.sh "$folder.zip" .upstream/tools
cp ".upstream/tools/$folder/$program" "$out/$triple/"
chmod +x "$out/$triple/$program"
bash Scripts/fetch-release-file.sh perfetto-ui.zip .upstream/viewer
python3 -I Scripts/viewer-page.py .upstream/viewer Scripts/viewer-page.js "$out/runtime/trace_viewer.html"

# The libraries in Perfetto's files change with its releases, and their licenses have to come along. A check can't find them all: the ones
# compiled into the query program and the WebAssembly files carry no name. So each release of Perfetto waits until a person has looked at it.
tag=$(grep -m1 '"tag"' upstream.json | cut -d'"' -f4)
grep -qF "Checked against Perfetto $tag." LICENSES/trace_viewer.txt ||
  { echo "error: check the licenses of the libraries in Perfetto $tag's program and viewer, then name $tag in LICENSES/trace_viewer.txt" >&2; exit 1; }
# The viewer's code names the packages it contains, which covers the larger part of them.
bundles=(.upstream/viewer/*/{frontend,engine}_bundle.js)
named=$({ grep -ohE 'node_modules/\.pnpm/[^/]+/node_modules/(@[^/]+/)?[^/"'"'"' ]+' "${bundles[@]}" || [ $? = 1 ]; } | sed -E 's#.*/node_modules/##')
[ -n "$named" ] || { echo "error: the viewer's code no longer names its packages, so their licenses can't be checked" >&2; exit 1; }
# grep answers 1 when it finds nothing and 2 when it can't read a file, which has to stop the build.
# Parts the bundler made itself are named after "\0" instead, and there may be none.
made=$({ grep -ohE '#region \\0(@[^+ ]+\+)?[^@:/ ]+(@[^/ ]+)?/' "${bundles[@]}" || [ $? = 1 ]; } | sed -E 's/#region .0//; s/@[0-9][^/]*//; s#/$##; s#\+#/#')
packages=$(printf '%s\n%s\n' "$named" "$made" | sed '/^$/d' | sort -u)
for package in $packages; do
  grep -qxF -- "- $package" LICENSES/trace_viewer.txt || { echo "error: LICENSES/trace_viewer.txt has no license of $package, which the viewer contains" >&2; exit 1; }
done
echo "packaged $out"
