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

# The packages in the viewer change with Perfetto, and their licenses have to come along.
# shortcut: sees only the packages the viewer names itself, not theirs; raise it when one of those brings a new license.
tag=$(jq -r .tag upstream.json | tr -d '\r')
curl -fsSL --retry 5 --retry-all-errors -o .upstream/viewer-package.json "https://raw.githubusercontent.com/google/perfetto/$tag/ui/package.json"
while read -r package; do
  grep -qxF -- "- $package" LICENSES/trace_viewer.txt || { echo "error: LICENSES/trace_viewer.txt has no license of $package, which the viewer now contains" >&2; exit 1; }
done < <(jq -r '.dependencies | keys[]' .upstream/viewer-package.json | tr -d '\r')
echo "packaged $out"
