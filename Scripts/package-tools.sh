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

# The packages in the viewer change with Perfetto, and their licenses have to come along. The viewer's code names the package of each part.
# shortcut: libraries compiled into the query program or the viewer's WebAssembly files are not seen here; read Perfetto's release notes
# for new ones, and add a check when Perfetto publishes a list of them.
packages=$({ grep -ohE 'node_modules/\.pnpm/[^/]+/node_modules/(@[^/]+/)?[^/"'"'"' ]+' .upstream/viewer/*/frontend_bundle.js || true; } | sed -E 's#.*/node_modules/##' | sort -u)
[ -n "$packages" ] || { echo "error: the viewer's code no longer names its packages, so their licenses can't be checked" >&2; exit 1; }
for package in $packages; do
  grep -qxF -- "- $package" LICENSES/trace_viewer.txt || { echo "error: LICENSES/trace_viewer.txt has no license of $package, which the viewer contains" >&2; exit 1; }
done
echo "packaged $out"
